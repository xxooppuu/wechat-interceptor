// language: Objective-C, file: LaunchServicesBridge.m
// *every selector is guarded with respondsToSelector — private API drifts per iOS build*
#import "LaunchServicesBridge.h"
#import <objc/message.h>

static id wxs_workspace(void) {
    Class cls = NSClassFromString(@"LSApplicationWorkspace");
    if (!cls) return nil;
    if (![cls respondsToSelector:@selector(defaultWorkspace)]) return nil;
    return [cls performSelector:@selector(defaultWorkspace)];
}

static id wxs_proxy(NSString *bundle_id) {
    Class cls = NSClassFromString(@"LSApplicationProxy");
    if (!cls || !bundle_id) return nil;
    SEL sel = @selector(applicationProxyForIdentifier:);
    if (![cls respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL, id))objc_msgSend)(cls, sel, bundle_id);
}

BOOL WXS_open_url_for_bundle(NSString *bundle_id, NSURL *url) {
    if (!url) return NO;
    id ws = wxs_workspace();
    if (!ws) return NO;

    NSDictionary *opts = @{
        @"UIApplicationLaunchOptionsSourceApplicationKey": bundle_id ?: @"",
        @"UIApplicationOpenURLOptionsSourceApplicationKey": bundle_id ?: @"",
        @"_WXSIntercept": @YES,
    };

    SEL sel = @selector(openURL:withOptions:);
    if ([ws respondsToSelector:sel]) {
        BOOL ok = ((BOOL (*)(id, SEL, id, id))objc_msgSend)(ws, sel, url, opts);
        if (ok) return YES;
    }

    sel = @selector(openSensitiveURL:withOptions:);
    if ([ws respondsToSelector:sel]) {
        return ((BOOL (*)(id, SEL, id, id))objc_msgSend)(ws, sel, url, opts);
    }
    return NO;
}

BOOL WXS_open_sensitive_url(NSURL *url, NSDictionary *options) {
    id ws = wxs_workspace();
    if (!ws || !url) return NO;
    SEL sel = @selector(openSensitiveURL:withOptions:);
    if (![ws respondsToSelector:sel]) return NO;
    return ((BOOL (*)(id, SEL, id, id))objc_msgSend)(ws, sel, url, options ?: @{});
}

static NSURL *wxs_proxy_url(NSString *bundle_id, NSString *key) {
    id proxy = wxs_proxy(bundle_id);
    if (!proxy) return nil;
    SEL sel = NSSelectorFromString(key);
    if (![proxy respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(proxy, sel);
}

NSURL *WXS_app_bundle_url(NSString *bundle_id) {
    NSURL *u = wxs_proxy_url(bundle_id, @"bundleURL");
    if (u) return u;
    return wxs_proxy_url(bundle_id, @"bundleContainerURL");
}

NSURL *WXS_app_data_container(NSString *bundle_id) {
    NSURL *u = wxs_proxy_url(bundle_id, @"dataContainerURL");
    if (u) return u;
    return wxs_proxy_url(bundle_id, @"groupContainerURLs");
}
