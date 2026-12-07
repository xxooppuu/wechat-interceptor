// language: Objective-C, file: LaunchServicesBridge.h
// *private LaunchServices API resolved with NSClassFromString — no header, no link, no entitlement*
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Best-effort re-dispatch of `url` toward the app that owns `bundle_id`.
/// Uses -[LSApplicationWorkspace openURL:withOptions:] with the source-application
/// hint set. Returns NO when LaunchServices refused or the class is missing.
BOOL WXS_open_url_for_bundle(NSString *bundle_id, NSURL *url);

/// -[LSApplicationWorkspace openSensitiveURL:withOptions:]. Resolves the scheme
/// through LaunchServices, so if this app won the scheme it can bounce back here.
BOOL WXS_open_sensitive_url(NSURL *url, NSDictionary * _Nullable options);

/// Bundle URL on disk for an installed application, or nil.
NSURL * _Nullable WXS_app_bundle_url(NSString *bundle_id);

/// Writable data container of an installed application, or nil.
NSURL * _Nullable WXS_app_data_container(NSString *bundle_id);

NS_ASSUME_NONNULL_END
