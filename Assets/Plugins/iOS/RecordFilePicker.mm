#import <UIKit/UIKit.h>
#import "UnityInterface.h"

@interface LaneWeaverRecordPicker : NSObject <UIDocumentPickerDelegate>
@property(nonatomic, copy) NSString *receiver;
@property(nonatomic, copy) NSString *callback;
@property(nonatomic, copy) NSString *contents;
@end

@implementation LaneWeaverRecordPicker

- (void)sendResult:(NSDictionary *)result {
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:result options:0 error:&error];
    if (error || data == nil) return;
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    UnitySendMessage(self.receiver.UTF8String, self.callback.UTF8String, json.UTF8String);
}

- (void)presentExport {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"lane-weaver-records.json"];
    NSError *error = nil;
    [self.contents writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&error];
    if (error) {
        [self sendResult:@{@"operation":@"export", @"success":@NO, @"message":error.localizedDescription}];
        return;
    }

    UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
    UIViewController *controller = UnityGetGLViewController();
    UIPopoverPresentationController *popover = activity.popoverPresentationController;
    if (popover) {
        popover.sourceView = controller.view;
        popover.sourceRect = CGRectMake(CGRectGetMidX(controller.view.bounds), CGRectGetMidY(controller.view.bounds), 1, 1);
    }
    activity.completionWithItemsHandler = ^(UIActivityType type, BOOL completed, NSArray *items, NSError *activityError) {
        [self sendResult:@{@"operation":@"export", @"success":@(completed), @"cancelled":@(!completed), @"message":completed ? @"Records shared." : @"Export cancelled."}];
    };
    [controller presentViewController:activity animated:YES completion:nil];
}

- (void)presentImport {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.json"] inMode:UIDocumentPickerModeImport];
    picker.delegate = self;
    [UnityGetGLViewController() presentViewController:picker animated:YES completion:nil];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    [self sendResult:@{@"operation":@"import", @"success":@NO, @"cancelled":@YES, @"message":@"Restore cancelled."}];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    BOOL access = [url startAccessingSecurityScopedResource];
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:url.path error:nil];
    if ([attributes[NSFileSize] unsignedLongLongValue] > 1024 * 1024) {
        if (access) [url stopAccessingSecurityScopedResource];
        [self sendResult:@{@"operation":@"import", @"success":@NO, @"message":@"Record file exceeds the 1 MB size limit."}];
        return;
    }
    NSError *error = nil;
    NSString *contents = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error];
    if (access) [url stopAccessingSecurityScopedResource];
    if (error || contents == nil) {
        [self sendResult:@{@"operation":@"import", @"success":@NO, @"message":error.localizedDescription ?: @"Could not read the selected file."}];
        return;
    }
    [self sendResult:@{@"operation":@"import", @"contents":contents, @"success":@YES, @"message":@"Record file selected."}];
}
@end

static LaneWeaverRecordPicker *g_recordPicker;

extern "C" void LaneWeaverExportJson(const char *json, const char *receiver, const char *callback) {
    dispatch_async(dispatch_get_main_queue(), ^{
        g_recordPicker = [LaneWeaverRecordPicker new];
        g_recordPicker.contents = [NSString stringWithUTF8String:json ?: ""];
        g_recordPicker.receiver = [NSString stringWithUTF8String:receiver ?: ""];
        g_recordPicker.callback = [NSString stringWithUTF8String:callback ?: ""];
        [g_recordPicker presentExport];
    });
}

extern "C" void LaneWeaverImportJson(const char *receiver, const char *callback) {
    dispatch_async(dispatch_get_main_queue(), ^{
        g_recordPicker = [LaneWeaverRecordPicker new];
        g_recordPicker.receiver = [NSString stringWithUTF8String:receiver ?: ""];
        g_recordPicker.callback = [NSString stringWithUTF8String:callback ?: ""];
        [g_recordPicker presentImport];
    });
}
