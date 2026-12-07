// language: Objective-C, file: Tweak.x
// *runtime: SpringBoard, iOS 15–18, substrate / ellekit*
// Hooks the LaunchServices entry points every app-to-WeChat handoff funnels through,
// logs the full payload, optionally rewrites params or swallows the jump.
//
// Hooks are installed with MSHookMessageEx behind an instancesRespondToSelector gate.
// Private LaunchServices selectors drift between iOS builds; a blind %hook on a method
// that does not exist leaves %orig pointing at NULL and takes SpringBoard down with it.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <substrate.h>

#define WXS_DIR     @"/var/mobile/Library/WeChatSpy"
#define WXS_LOG     @"/var/mobile/Library/WeChatSpy/capture.jsonl"
#define WXS_ENABLED @"/var/mobile/Library/WeChatSpy/enabled"
#define WXS_DROP    @"/var/mobile/Library/WeChatSpy/drop"
#define WXS_RULES   @"/var/mobile/Library/WeChatSpy/rules.plist"

static const NSUInteger WXS_RAW_CAP = 8192;

#pragma mark - log plumbing

static void wxs_write_line(NSString *line) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = dispatch_queue_create("com.iriscode.wechatspy.log", DISPATCH_QUEUE_SERIAL);
    });
    dispatch_async(q, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        if (![fm fileExistsAtPath:WXS_LOG]) [fm createFileAtPath:WXS_LOG contents:nil attributes:nil];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:WXS_LOG];
        if (!fh) return;
        @try {
            [fh seekToEndOfFile];
            [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        } @catch (NSException *e) {
            NSLog(@"[WeChatSpy] write failed: %@", e.reason);
        } @finally {
            [fh closeFile];
        }
    });
}

static BOOL wxs_enabled(void) {
    return [[NSFileManager defaultManager] fileExistsAtPath:WXS_ENABLED];
}

static BOOL wxs_dropping(void) {
    return [[NSFileManager defaultManager] fileExistsAtPath:WXS_DROP];
}

static NSString *wxs_escape(NSString *s) {
    if (!s) return @"";
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length + 8];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        switch (c) {
            case '"':  [out appendString:@"\\\""]; break;
            case '\\': [out appendString:@"\\\\"]; break;
            case '\n': [out appendString:@"\\n"];  break;
            case '\r': [out appendString:@"\\r"];  break;
            case '\t': [out appendString:@"\\t"];  break;
            default:
                if (c < 0x20) [out appendFormat:@"\\u%04x", c];
                else          [out appendFormat:@"%C", c];
        }
    }
    return out;
}

#pragma mark - payload parsing

static NSDictionary<NSString *, NSString *> *wxs_parse_query(NSString *raw) {
    NSMutableDictionary<NSString *, NSString *> *out = [NSMutableDictionary dictionary];
    if (raw.length == 0) return out;
    for (NSString *pair in [raw componentsSeparatedByString:@"&"]) {
        if (pair.length == 0) continue;
        NSRange eq = [pair rangeOfString:@"="];
        NSString *k, *v;
        if (eq.location == NSNotFound) { k = pair; v = @""; }
        else {
            k = [pair substringToIndex:eq.location];
            v = [pair substringFromIndex:eq.location + 1];
        }
        k = [k stringByRemovingPercentEncoding] ?: k;
        v = [v stringByRemovingPercentEncoding] ?: v;
        k = [k stringByReplacingOccurrencesOfString:@"+" withString:@" "];
        v = [v stringByReplacingOccurrencesOfString:@"+" withString:@" "];
        if (out[k]) {
            NSUInteger n = 2;
            while (out[[NSString stringWithFormat:@"%@#%lu", k, (unsigned long)n]]) n++;
            out[[NSString stringWithFormat:@"%@#%lu", k, (unsigned long)n]] = v;
        } else {
            out[k] = v;
        }
    }
    return out;
}

static NSDictionary *wxs_load_rules(void) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:WXS_RULES];
    return [d isKindOfClass:[NSDictionary class]] ? d : nil;
}

/// rules.plist — { "params" = { key = value }, "block_keys" = ( key, ... ) }
static NSURL *wxs_rewrite(NSURL *url, NSDictionary *rules) {
    if (!rules || ![url isKindOfClass:[NSURL class]]) return url;
    NSDictionary *params = rules[@"params"];
    NSArray *blockKeys = rules[@"block_keys"];
    BOOL hasParams = [params isKindOfClass:[NSDictionary class]] && params.count > 0;
    BOOL hasBlocks = [blockKeys isKindOfClass:[NSArray class]] && blockKeys.count > 0;
    if (!hasParams && !hasBlocks) return url;

    NSURLComponents *comps = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    if (!comps) return url;

    NSMutableArray<NSURLQueryItem *> *items = [NSMutableArray array];
    for (NSURLQueryItem *item in comps.queryItems ?: (NSArray<NSURLQueryItem *> *)@[]) {
        if (hasBlocks && [blockKeys containsObject:item.name]) continue;
        NSString *replacement = hasParams ? params[item.name] : nil;
        [items addObject:[NSURLQueryItem queryItemWithName:item.name value:replacement ?: item.value]];
    }
    if (hasParams) {
        [params enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL *stop) {
            BOOL present = NO;
            for (NSURLQueryItem *i in items) if ([i.name isEqualToString:k]) { present = YES; break; }
            if (!present) [items addObject:[NSURLQueryItem queryItemWithName:k value:v]];
        }];
    }
    comps.queryItems = items;
    return comps.URL ?: url;
}

#pragma mark - target detection

static BOOL wxs_is_wechat_target(NSURL *url) {
    if (![url isKindOfClass:[NSURL class]]) return NO;
    NSString *scheme = url.scheme.lowercaseString;
    if (!scheme) return NO;
    if ([scheme isEqualToString:@"weixin"] || [scheme isEqualToString:@"wechat"]) return YES;
    if ([scheme hasPrefix:@"wx"] && scheme.length == 18) return YES; // wx<16 hex appid>
    return NO;
}

static NSString *wxs_source_from_options(NSDictionary *options) {
    if (![options isKindOfClass:[NSDictionary class]]) return @"";
    static NSArray<NSString *> *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = @[@"UIApplicationLaunchOptionsSourceApplicationKey",
                 @"UIApplicationOpenURLOptionsSourceApplicationKey",
                 @"FBSOpenApplicationOptionKeyLaunchOrigin",
                 @"_LSLaunchOriginKey",
                 @"LSApplicationWorkspaceLaunchOptionSourceApplication",
                 @"source"];
    });
    for (NSString *k in keys) {
        id v = options[k];
        if ([v isKindOfClass:[NSString class]] && [v length]) return v;
    }
    return @"";
}

static void wxs_log_capture(NSURL *url, NSDictionary *options, NSString *via) {
    if (!wxs_is_wechat_target(url)) return;

    NSURLComponents *comps = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    NSDictionary<NSString *, NSString *> *params =
        wxs_parse_query(comps.percentEncodedQuery ?: comps.query);

    NSMutableString *mj = [NSMutableString string];
    [mj appendString:@"{"];
    [mj appendFormat:@"\"ts\":\"%@\",", [[[NSISO8601DateFormatter alloc] init] stringFromDate:[NSDate date]]];
    [mj appendFormat:@"\"via\":\"%@\",", wxs_escape(via)];
    [mj appendFormat:@"\"scheme\":\"%@\",", wxs_escape(url.scheme ?: @"")];
    [mj appendFormat:@"\"host\":\"%@\",", wxs_escape(comps.host ?: @"")];
    [mj appendFormat:@"\"path\":\"%@\",", wxs_escape(comps.path ?: @"")];
    [mj appendFormat:@"\"sourceApp\":\"%@\",", wxs_escape(wxs_source_from_options(options))];

    [mj appendString:@"\"params\":{"];
    __block NSUInteger i = 0;
    [params enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL *stop) {
        [mj appendFormat:@"%@\"%@\":\"%@\"", (i++ ? @"," : @""), wxs_escape(k), wxs_escape(v)];
    }];
    [mj appendString:@"},"];

    NSString *raw = url.absoluteString ?: @"";
    if (raw.length > WXS_RAW_CAP) {
        raw = [[raw substringToIndex:WXS_RAW_CAP] stringByAppendingString:@"...truncated"];
    }
    [mj appendFormat:@"\"raw\":\"%@\"", wxs_escape(raw)];
    [mj appendString:@"}\n"];

    wxs_write_line(mj);
    NSLog(@"[WeChatSpy] %@ %@", via, url.absoluteString);
}

/// the URL to actually dispatch: rewritten when rules exist, untouched otherwise
static NSURL *wxs_intercept(NSURL *url, NSDictionary *options, NSString *via) {
    if (!wxs_enabled()) return url;
    if (!wxs_is_wechat_target(url)) return url;
    wxs_log_capture(url, options, via);
    return wxs_rewrite(url, wxs_load_rules());
}

#pragma mark - originals

static BOOL (*wxs_ws_open_url)(id, SEL, NSURL *);
static BOOL (*wxs_ws_open_url_opts)(id, SEL, NSURL *, NSDictionary *);
static BOOL (*wxs_ws_open_sensitive)(id, SEL, NSURL *, NSDictionary *);
static BOOL (*wxs_app_open_url)(id, SEL, NSURL *);
static void (*wxs_app_open_url_opts)(id, SEL, NSURL *, NSDictionary *, void (^)(BOOL));
static BOOL (*wxs_ws_open_activity)(id, SEL, id, id, void (^)(BOOL, NSError *));

#pragma mark - hook bodies

static BOOL wxs_hook_ws_open_url(id self, SEL _cmd, NSURL *url) {
    NSURL *u = wxs_intercept(url, nil, @"ws.openURL:");
    if (wxs_dropping() && wxs_is_wechat_target(url)) return YES;
    return wxs_ws_open_url ? wxs_ws_open_url(self, _cmd, u) : NO;
}

static BOOL wxs_hook_ws_open_url_opts(id self, SEL _cmd, NSURL *url, NSDictionary *options) {
    NSURL *u = wxs_intercept(url, options, @"ws.openURL:withOptions:");
    if (wxs_dropping() && wxs_is_wechat_target(url)) return YES;
    return wxs_ws_open_url_opts ? wxs_ws_open_url_opts(self, _cmd, u, options) : NO;
}

static BOOL wxs_hook_ws_open_sensitive(id self, SEL _cmd, NSURL *url, NSDictionary *options) {
    NSURL *u = wxs_intercept(url, options, @"ws.openSensitiveURL:withOptions:");
    if (wxs_dropping() && wxs_is_wechat_target(url)) return YES;
    return wxs_ws_open_sensitive ? wxs_ws_open_sensitive(self, _cmd, u, options) : NO;
}

static BOOL wxs_hook_ws_open_activity(id self, SEL _cmd, id activity, id proxy,
                                      void (^completion)(BOOL, NSError *)) {
    NSURL *candidate = nil;
    @try { candidate = [activity valueForKey:@"webpageURL"]; } @catch (__unused NSException *e) {}
    if (wxs_enabled() && wxs_is_wechat_target(candidate)) {
        NSMutableDictionary *opts = [NSMutableDictionary dictionary];
        id bundle = nil;
        @try { bundle = [proxy valueForKey:@"bundleIdentifier"]; } @catch (__unused NSException *e) {}
        if ([bundle isKindOfClass:[NSString class]]) {
            opts[@"UIApplicationLaunchOptionsSourceApplicationKey"] = bundle;
        }
        wxs_log_capture(candidate, opts, @"ws.openUserActivity");
    }
    return wxs_ws_open_activity ? wxs_ws_open_activity(self, _cmd, activity, proxy, completion) : NO;
}

static BOOL wxs_hook_app_open_url(id self, SEL _cmd, NSURL *url) {
    NSURL *u = wxs_intercept(url, nil, @"UIApplication.openURL:");
    if (wxs_dropping() && wxs_is_wechat_target(url)) return YES;
    return wxs_app_open_url ? wxs_app_open_url(self, _cmd, u) : NO;
}

static void wxs_hook_app_open_url_opts(id self, SEL _cmd, NSURL *url, NSDictionary *options,
                                       void (^completion)(BOOL)) {
    NSURL *u = wxs_intercept(url, options, @"UIApplication.openURL:options:");
    if (wxs_dropping() && wxs_is_wechat_target(url)) {
        if (completion) completion(YES);
        return;
    }
    if (wxs_app_open_url_opts) wxs_app_open_url_opts(self, _cmd, u, options, completion);
}

#pragma mark - install

static void wxs_install(Class cls, SEL sel, IMP replacement, IMP *original) {
    if (!cls) return;
    if (!class_respondsToSelector(object_getClass(cls), sel) &&
        !class_respondsToSelector(cls, sel)) {
        return;
    }
    MSHookMessageEx(cls, sel, replacement, original);
}

__attribute__((constructor))
static void wxs_bootstrap(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:WXS_DIR withIntermediateDirectories:YES attributes:nil error:nil];

    NSString *marker = [WXS_DIR stringByAppendingPathComponent:@".initialized"];
    if (![fm fileExistsAtPath:marker]) {
        [fm createFileAtPath:WXS_ENABLED contents:nil attributes:nil];
        [fm createFileAtPath:marker contents:nil attributes:nil];
    }

    Class ws = objc_getClass("LSApplicationWorkspace");
    wxs_install(ws, @selector(openURL:), (IMP)wxs_hook_ws_open_url, (IMP *)&wxs_ws_open_url);
    wxs_install(ws, @selector(openURL:withOptions:), (IMP)wxs_hook_ws_open_url_opts, (IMP *)&wxs_ws_open_url_opts);
    wxs_install(ws, @selector(openSensitiveURL:withOptions:), (IMP)wxs_hook_ws_open_sensitive, (IMP *)&wxs_ws_open_sensitive);
    wxs_install(ws, @selector(openUserActivity:withApplicationProxy:completionHandler:),
                (IMP)wxs_hook_ws_open_activity, (IMP *)&wxs_ws_open_activity);

    Class app = objc_getClass("UIApplication");
    wxs_install(app, @selector(openURL:), (IMP)wxs_hook_app_open_url, (IMP *)&wxs_app_open_url);
    wxs_install(app, @selector(openURL:options:completionHandler:),
                (IMP)wxs_hook_app_open_url_opts, (IMP *)&wxs_app_open_url_opts);

    NSLog(@"[WeChatSpy] installed — ws=%p app=%p enabled=%d", ws, app, wxs_enabled());
}
