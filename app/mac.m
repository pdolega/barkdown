#import <AppKit/AppKit.h>
#import <CoreServices/CoreServices.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <mach/mach.h>
#include <malloc/malloc.h>
#include <crt_externs.h>
#include <fcntl.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// `build.sh` writes this for as long as it builds. Without it nothing is known.
#if __has_include("build_info.h")
#include "build_info.h"
#else
#define SHRIKE_BUILD ""
#endif

size_t shrike_build_info(uint8_t *out, size_t len) {
    size_t n = MIN(strlen(SHRIKE_BUILD), len);
    memcpy(out, SHRIKE_BUILD, n);
    return n;
}

// Started from a terminal, the app goes on in a process of its own, so the
// prompt comes back and closing the terminal does not close the window. AppKit
// cannot live in a fork: the program is started anew, with the same arguments
// and folder. True when that worked and this process should end.
bool shrike_detach(void) {
    if (!isatty(STDIN_FILENO) && !isatty(STDOUT_FILENO) && !isatty(STDERR_FILENO)) return false;
    char path[4096];
    uint32_t size = sizeof path;
    if (_NSGetExecutablePath(path, &size) != 0) return false;
    // macOS names a program without a bundle by its file: the Dock and the app
    // switcher as it is on disk, which is why it is built as "Shrike", others
    // as it was started, which users type in lowercase or through a link. Disks
    // normally do not tell the cases apart; on one that does the name stays.
    char real[PATH_MAX];
    if (realpath(path, real)) {
        char *name = strrchr(real, '/') + 1;
        if (strcmp(name, "shrike") == 0) {
            name[0] = 'S';
            if (access(real, X_OK) != 0) name[0] = 's';
        }
        strlcpy(path, real, sizeof path);
    }
    posix_spawn_file_actions_t files;
    posix_spawnattr_t attr;
    if (posix_spawn_file_actions_init(&files) != 0) return false;
    if (posix_spawnattr_init(&attr) != 0) {
        posix_spawn_file_actions_destroy(&files);
        return false;
    }
    // Without a terminal on any of these the new process does not do this again.
    int bad = posix_spawn_file_actions_addopen(&files, STDIN_FILENO, "/dev/null", O_RDONLY, 0);
    bad |= posix_spawn_file_actions_addopen(&files, STDOUT_FILENO, "/dev/null", O_WRONLY, 0);
    bad |= posix_spawn_file_actions_addopen(&files, STDERR_FILENO, "/dev/null", O_WRONLY, 0);
    bad |= posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETSID);
    pid_t pid = 0;
    bool ok = bad == 0 && posix_spawn(&pid, path, &files, &attr, *_NSGetArgv(), *_NSGetEnviron()) == 0;
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&files);
    return ok;
}

// Goes to where the assets are, beside the program or in its bundle: they are
// looked up from the current folder, and that is wherever the user typed the
// command.
void shrike_find_assets(void) {
    @autoreleasepool {
        NSString *dir = NSBundle.mainBundle.executablePath.stringByResolvingSymlinksInPath.stringByDeletingLastPathComponent;
        NSString *resources = [dir.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Resources"];
        for (NSString *place in @[dir, resources]) {
            if (![NSFileManager.defaultManager fileExistsAtPath:[place stringByAppendingPathComponent:@"assets/fonts"]]) continue;
            (void)chdir(place.fileSystemRepresentation);
            return;
        }
    }
}

// The bundle has its icon from its Info.plist. The bare program, as it is
// started from a terminal, would show a blank one in the Dock.
void shrike_show_icon(void) {
    if (NSBundle.mainBundle.bundleIdentifier) return;
    NSImage *icon = [[NSImage alloc] initWithContentsOfFile:@"assets/Shrike.icns"];
    if (icon) NSApp.applicationIconImage = icon;
}

// --- One window for all files -------------------------------------------------

// Paths given to later launches or by Finder, NUL after each, until the loop
// takes them.
static NSMutableData *handed;
static bool was_called;

// The loop sleeps until something happens in the window.
static void wake_loop(void) {
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0
        timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:NO];
}

static void take_in(NSData *paths) {
    if (!handed) handed = [NSMutableData data];
    if (paths) [handed appendData:paths];
    was_called = true;
    wake_loop();
}

static NSData *packed(NSArray<NSURL *> *files) {
    NSMutableData *paths = [NSMutableData data];
    for (NSURL *file in files) {
        const char *path = file.fileSystemRepresentation;
        [paths appendBytes:path length:strlen(path) + 1];
    }
    return paths;
}

static CFDataRef on_handed(CFMessagePortRef port, SInt32 kind, CFDataRef data, void *info) {
    (void)port; (void)kind; (void)info;
    take_in((__bridge NSData *)data);
    return NULL;
}

// Finder names files in an event, not as arguments, also when it starts the app
// for them.
@interface ShrikeFinder : NSObject
@end
@implementation ShrikeFinder
- (void)open:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    (void)reply;
    NSAppleEventDescriptor *files = [event paramDescriptorForKeyword:keyDirectObject];
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    for (NSInteger i = 1; i <= files.numberOfItems; i++) {
        NSURL *url = [files descriptorAtIndex:i].fileURLValue;
        if (url) [urls addObject:url];
    }
    take_in(packed(urls));
}
@end

// AppKit sets a handler of its own while it starts, so this one comes after.
static void listen_to_finder(void) {
    static ShrikeFinder *finder;
    finder = [ShrikeFinder new];
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationWillFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        (void)n;
        [NSAppleEventManager.sharedAppleEventManager setEventHandler:finder andSelector:@selector(open:reply:) forEventClass:kCoreEventClass andEventID:kAEOpenDocuments];
    }];
}

static NSString *port_name(const uint8_t *name, size_t len) {
    return [[NSString alloc] initWithBytes:name length:len encoding:NSUTF8StringEncoding];
}

// Gives `paths` (NUL after each) to the Shrike running as `name`. False when
// there is none, or it does not answer.
bool shrike_hand_over(const uint8_t *name, size_t name_len, const uint8_t *paths, size_t len) {
    @autoreleasepool {
        CFMessagePortRef port = CFMessagePortCreateRemote(NULL, (__bridge CFStringRef)port_name(name, name_len));
        if (!port) return false;
        NSData *data = [NSData dataWithBytes:paths length:len];
        if (len == 0 && NSBundle.mainBundle.bundleIdentifier) {
            // Maybe Finder started this one for a file, while the one that is
            // running came from the terminal: the file has to go along.
            listen_to_finder();
            [NSApplication sharedApplication];
            [NSApp finishLaunching];
            NSDate *until = [NSDate dateWithTimeIntervalSinceNow:0.5];
            while (!handed && until.timeIntervalSinceNow > 0) {
                NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:until inMode:NSDefaultRunLoopMode dequeue:YES];
                if (e) [NSApp sendEvent:e];
            }
            if (handed) data = handed;
        }
        SInt32 sent = CFMessagePortSendRequest(port, 1, (__bridge CFDataRef)data, 5.0, 5.0, kCFRunLoopDefaultMode, NULL);
        CFRelease(port);
        return sent == kCFMessagePortSuccess;
    }
}

// Takes files from later launches and from Finder from now on. False when another process
// already does under this name.
bool shrike_listen(const uint8_t *name, size_t name_len) {
    @autoreleasepool {
        CFMessagePortRef port = CFMessagePortCreateLocal(NULL, (__bridge CFStringRef)port_name(name, name_len), on_handed, NULL, NULL);
        if (!port) return false;
        CFRunLoopSourceRef source = CFMessagePortCreateRunLoopSource(NULL, port, 0);
        CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
        CFRelease(source);
        listen_to_finder();
        return true;
    }
}

// Lies over the page, unseen, and takes text files that are dropped on it.
// Clicks go through to what is below.
@interface ShrikeDrop : NSView
@end
@implementation ShrikeDrop
- (NSView *)hitTest:(NSPoint)point { (void)point; return nil; }
- (NSArray<NSURL *> *)filesIn:(id<NSDraggingInfo>)drag {
    return [drag.draggingPasteboard readObjectsForClasses:@[NSURL.class] options:@{
        NSPasteboardURLReadingFileURLsOnlyKey: @YES, NSPasteboardURLReadingContentsConformToTypesKey: @[@"public.text"] }];
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)drag { return [self filesIn:drag].count ? NSDragOperationCopy : NSDragOperationNone; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)drag {
    NSArray<NSURL *> *files = [self filesIn:drag];
    if (files.count) take_in(packed(files));
    return files.count > 0;
}
@end

void shrike_accept_drops(void) {
    for (NSWindow *w in NSApp.windows) {
        if (!w.titlebarAppearsTransparent) continue;
        ShrikeDrop *drop = [[ShrikeDrop alloc] initWithFrame:w.contentView.bounds];
        drop.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [drop registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
        [w.contentView addSubview:drop];
    }
}

// Whether another launch called since the last time, and how long its paths are.
bool shrike_was_called(uint64_t *len) {
    bool called = was_called;
    was_called = false;
    *len = handed.length;
    return called;
}

void shrike_take_handed(uint8_t *out, size_t len) {
    [handed getBytes:out length:len];
    [handed replaceBytesInRange:NSMakeRange(0, MIN(len, handed.length)) withBytes:NULL length:0];
}

static void show_window(void) {
    for (NSWindow *w in NSApp.windows) {
        if (!w.titlebarAppearsTransparent) continue;
        if (w.miniaturized) [w deminiaturize:nil];
        [w makeKeyAndOrderFront:nil];
    }
}

void shrike_come_forward(void) {
    show_window();
    [NSApp unhide:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

// The window's title bar is transparent, and AppKit ignores double clicks on
// those unless told otherwise. With this they do what the user has chosen in
// System Settings, as on any other window. The property is not in the public
// headers, so it is looked up first: without it nothing changes.
void shrike_title_bar_double_click(void) {
    SEL set = NSSelectorFromString(@"setTitlebarHandlesDoubleClickWhenTransparent:");
    for (NSWindow *w in NSApp.windows) {
        if (w.titlebarAppearsTransparent && [w respondsToSelector:set]) {
            ((void (*)(id, SEL, BOOL))[w methodForSelector:set])(w, set, YES);
        }
    }
}

// Opens a file in the app the user has for plain text. The config file has no
// extension to choose one by. False when it could not be started.
bool shrike_edit_text(const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSString *name = [[NSString alloc] initWithBytes:path length:len encoding:NSUTF8StringEncoding];
        if (!name) return false;
        NSWorkspace *apps = NSWorkspace.sharedWorkspace;
        NSURL *editor = [apps URLForApplicationToOpenContentType:UTTypePlainText];
        // Here the comments would show as headings.
        if (!editor || [[NSBundle bundleWithURL:editor].bundleIdentifier isEqualToString:@"local.shrike.editor"]) {
            editor = [apps URLForApplicationWithBundleIdentifier:@"com.apple.TextEdit"];
        }
        if (!editor) return false;
        NSArray *files = @[[NSURL fileURLWithPath:name isDirectory:NO]];
        LSLaunchURLSpec how = { .appURL = (__bridge CFURLRef)editor, .itemURLs = (__bridge CFArrayRef)files, .launchFlags = kLSLaunchDefaults };
        return LSOpenFromURLSpec(&how, NULL) == noErr;
    }
}

// --- The config file in the app menu --------------------------------------------

static bool settings_chosen, reload_chosen;

@interface ShrikeSettings : NSObject <NSMenuItemValidation>
@end
@implementation ShrikeSettings
- (void)edit:(id)sender { (void)sender; settings_chosen = true; wake_loop(); }
- (void)reload:(id)sender { (void)sender; reload_chosen = true; wake_loop(); }
// While a file dialog is open the loop waits for that.
- (BOOL)validateMenuItem:(NSMenuItem *)item { (void)item; return !NSApp.modalWindow; }
@end

// The menu is the one `ui` makes, so these go into it, right above Hide, with a
// divider below them. Whatever else is in the menu stays as it is.
void shrike_add_settings_menu(void) {
    static ShrikeSettings *target;
    NSMenu *menu = [NSApp.mainMenu itemAtIndex:0].submenu;
    if (target || !menu) return;
    target = [ShrikeSettings new];
    NSUInteger hide = [menu.itemArray indexOfObjectPassingTest:^BOOL(NSMenuItem *item, NSUInteger i, BOOL *stop) {
        (void)i; (void)stop;
        return item.action == @selector(hide:);
    }];
    NSInteger at = hide == NSNotFound ? 0 : (NSInteger)hide;
    NSMenuItem *edit = [menu insertItemWithTitle:@"Settings…" action:@selector(edit:) keyEquivalent:@"," atIndex:at];
    NSMenuItem *reload = [menu insertItemWithTitle:@"Reload Configuration" action:@selector(reload:) keyEquivalent:@"" atIndex:at + 1];
    edit.target = reload.target = target;
    [menu insertItem:NSMenuItem.separatorItem atIndex:at + 2];
}

bool shrike_settings_chosen(void) { bool was = settings_chosen; settings_chosen = false; return was; }
bool shrike_reload_chosen(void) { bool was = reload_chosen; reload_chosen = false; return was; }

// How the user wants scrollbars in all apps, see `Mac.scrollbar_wish`. Asked for
// every turn, so it is only looked up again once macOS says that it changed.
uint32_t shrike_scrollbar_wish(void) {
    static uint32_t wish;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void (^look)(NSNotification *) = ^(NSNotification *n) {
            (void)n;
            NSWorkspace *ws = NSWorkspace.sharedWorkspace;
            wish = (NSScroller.preferredScrollerStyle == NSScrollerStyleLegacy ? 1 : 0)
                 | (ws.accessibilityDisplayShouldReduceMotion ? 2 : 0)
                 | (ws.accessibilityDisplayShouldIncreaseContrast ? 4 : 0);
        };
        look(nil);
        [NSNotificationCenter.defaultCenter addObserverForName:NSPreferredScrollerStyleDidChangeNotification object:nil queue:nil usingBlock:look];
        [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil queue:nil usingBlock:look];
    });
    return wish;
}

// --- The application menu -----------------------------------------------------

static bool about_chosen;

@interface ShrikeAbout : NSObject
@end
@implementation ShrikeAbout
- (void)chooseAbout:(id)sender {
    (void)sender;
    about_chosen = true;
    // The panel is in the window, which may be in the Dock.
    show_window();
    wake_loop();
}
@end

// Adds to the menu that `ui` made, next to the name of the app in the menu bar.
// Looks for the other items by what they do: there may be more of them.
static void add_about(NSMenu *menu) {
    static ShrikeAbout *about;
    if (!about) about = [ShrikeAbout new];
    // `ui` names these after the window, and that is the file that was open first.
    for (NSMenuItem *item in menu.itemArray) {
        if (item.action == @selector(hide:)) item.title = @"Hide Shrike";
        if ([item.keyEquivalent isEqualToString:@"q"]) item.title = @"Quit Shrike";
    }
    [menu insertItemWithTitle:@"About Shrike" action:@selector(chooseAbout:) keyEquivalent:@"" atIndex:0].target = about;
    [menu insertItem:NSMenuItem.separatorItem atIndex:1];
}

void shrike_add_about(void) {
    NSMenu *menu = NSApp.mainMenu.itemArray.firstObject.submenu;
    if (menu) add_about(menu);
}

bool shrike_about_chosen(void) {
    bool chosen = about_chosen;
    about_chosen = false;
    return chosen;
}

size_t shrike_try_menu(uint64_t at, uint8_t *out, size_t cap) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSMenu *menu = [NSMenu new];
        [menu addItemWithTitle:@"Hide a.md" action:@selector(hide:) keyEquivalent:@"h"];
        [menu addItemWithTitle:@"Hide Others" action:@selector(hideOtherApplications:) keyEquivalent:@"h"].keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagOption;
        [menu addItemWithTitle:@"Show All" action:@selector(unhideAllApplications:) keyEquivalent:@""];
        [menu addItem:NSMenuItem.separatorItem];
        [menu addItemWithTitle:@"Quit a.md" action:@selector(terminate:) keyEquivalent:@"q"];
        add_about(menu);
        NSMutableArray<NSString *> *titles = [NSMutableArray array];
        for (NSMenuItem *item in menu.itemArray) {
            bool opt = item.keyEquivalentModifierMask & NSEventModifierFlagOption;
            [titles addObject:item.separatorItem ? @"-" : [NSString stringWithFormat:@"%@ %@ %@%@", item.title, NSStringFromSelector(item.action), opt ? @"opt+" : @"", item.keyEquivalent]];
        }
        NSMenuItem *chosen = menu.itemArray[at];
        [NSApp sendAction:chosen.action to:chosen.target from:chosen];
        NSData *text = [[titles componentsJoinedByString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
        size_t n = MIN(text.length, cap);
        [text getBytes:out length:n];
        return n;
    }
}

// --- Headings in the View menu --------------------------------------------------

static bool headings_chosen;
static NSMenuItem *headings_item;

@interface ShrikeHeadings : NSObject <NSMenuItemValidation>
@end
@implementation ShrikeHeadings
- (void)chooseHeadings:(id)sender {
    (void)sender;
    headings_chosen = true;
    // The list is in the window, which may be in the Dock.
    show_window();
    wake_loop();
}
// While a file dialog is open the loop waits for that.
- (BOOL)validateMenuItem:(NSMenuItem *)item { (void)item; return !NSApp.modalWindow; }
@end

// First in the View menu, above what `ui` and macOS put there.
static NSMenuItem *add_headings(NSMenu *view) {
    static ShrikeHeadings *target;
    if (!target) target = [ShrikeHeadings new];
    NSMenuItem *item = [view insertItemWithTitle:@"Jump to Heading…" action:@selector(chooseHeadings:) keyEquivalent:@"" atIndex:0];
    item.target = target;
    [view insertItem:NSMenuItem.separatorItem atIndex:1];
    return item;
}

// `keys` are as in the config file, "cmd+shift+o", or empty for none.
static void set_keys(NSMenuItem *item, NSString *keys) {
    NSDictionary<NSString *, NSNumber *> *held = @{ @"cmd": @(NSEventModifierFlagCommand), @"ctrl": @(NSEventModifierFlagControl), @"opt": @(NSEventModifierFlagOption), @"shift": @(NSEventModifierFlagShift) };
    NSDictionary<NSString *, NSNumber *> *named = @{
        @"tab": @(NSTabCharacter), @"enter": @(NSCarriageReturnCharacter), @"escape": @0x1B, @"space": @' ', @"backspace": @(NSBackspaceCharacter), @"plus": @'+',
        @"delete": @(NSDeleteFunctionKey), @"home": @(NSHomeFunctionKey), @"end": @(NSEndFunctionKey), @"pageup": @(NSPageUpFunctionKey), @"pagedown": @(NSPageDownFunctionKey),
        @"left": @(NSLeftArrowFunctionKey), @"right": @(NSRightArrowFunctionKey), @"up": @(NSUpArrowFunctionKey), @"down": @(NSDownArrowFunctionKey) };
    NSArray<NSString *> *parts = [keys componentsSeparatedByString:@"+"];
    NSString *key = parts.lastObject;
    NSEventModifierFlags mask = 0;
    for (NSString *part in parts) mask |= held[part].unsignedIntegerValue;
    int number = [key hasPrefix:@"f"] ? [key substringFromIndex:1].intValue : 0;
    unichar special = number > 0 ? (unichar)(NSF1FunctionKey + number - 1) : named[key].unsignedShortValue;
    item.keyEquivalent = special ? [NSString stringWithCharacters:&special length:1] : key;
    item.keyEquivalentModifierMask = mask;
}

void shrike_add_headings(void) {
    if (headings_item) return;
    for (NSMenuItem *top in NSApp.mainMenu.itemArray) {
        if ([top.submenu indexOfItemWithTarget:nil andAction:@selector(toggleFullScreen:)] >= 0) headings_item = add_headings(top.submenu);
        if (headings_item) return;
    }
}

void shrike_set_headings_keys(const uint8_t *keys, size_t len) {
    @autoreleasepool { if (headings_item) set_keys(headings_item, port_name(keys, len)); }
}

bool shrike_headings_chosen(void) {
    bool chosen = headings_chosen;
    headings_chosen = false;
    return chosen;
}

size_t shrike_try_view_menu(const uint8_t *keys, size_t len, uint8_t *out, size_t cap) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSMenu *menu = [NSMenu new];
        [menu addItemWithTitle:@"Enter Full Screen" action:@selector(toggleFullScreen:) keyEquivalent:@"f"].keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;
        NSMenuItem *added = add_headings(menu);
        set_keys(added, port_name(keys, len));
        NSMutableArray<NSString *> *titles = [NSMutableArray array];
        for (NSMenuItem *item in menu.itemArray) {
            NSEventModifierFlags m = item.keyEquivalentModifierMask;
            NSString *held = [NSString stringWithFormat:@"%@%@%@%@", m & NSEventModifierFlagControl ? @"ctrl+" : @"", m & NSEventModifierFlagCommand ? @"cmd+" : @"", m & NSEventModifierFlagOption ? @"opt+" : @"", m & NSEventModifierFlagShift ? @"shift+" : @""];
            unichar c = item.keyEquivalent.length ? [item.keyEquivalent characterAtIndex:0] : 0;
            NSString *key = c < 0x20 || c > 0x7E ? [NSString stringWithFormat:@"%04X", c] : item.keyEquivalent;
            [titles addObject:item.separatorItem ? @"-" : [NSString stringWithFormat:@"%@ %@ %@%@", item.title, NSStringFromSelector(item.action), held, key]];
        }
        [NSApp sendAction:added.action to:added.target from:added];
        NSData *text = [[titles componentsJoinedByString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
        size_t n = MIN(text.length, cap);
        [text getBytes:out length:n];
        return n;
    }
}

// --- Where the window is ------------------------------------------------------

// Half of the screen, but wide enough for the text next to the sidebar on a
// small one.
static NSRect first_place(NSRect screen) {
    CGFloat w = MIN(MAX(screen.size.width * 0.5, 1100), screen.size.width * 0.9);
    CGFloat h = screen.size.height * 0.85;
    return NSIntegralRect(NSMakeRect(NSMidX(screen) - w / 2, NSMidY(screen) - h / 2, w, h));
}

// Puts the window where it was the last time and remembers it from now on, in
// the user's macOS preferences under `name`. They have a domain of their own:
// the bare program and the bundle would each use another one. AppKit moves a
// window whose screen is gone to one that is there.
void shrike_place_window(const uint8_t *name, size_t len) {
    @autoreleasepool {
        NSWindow *win = nil;
        for (NSWindow *w in NSApp.windows) if (w.titlebarAppearsTransparent) win = w;
        if (!win) return;
        NSUserDefaults *kept = [[NSUserDefaults alloc] initWithSuiteName:@"local.shrike.window"];
        NSString *key = port_name(name, len);
        NSString *place = [kept stringForKey:key];
        NSScreen *screen = win.screen ?: NSScreen.mainScreen;
        if (place) [win setFrameFromString:place];
        else if (screen) [win setFrame:first_place(screen.visibleFrame) display:NO];

        // The size of full screen is not one to come back to, nor are those on
        // the way there and back.
        __block bool full = false;
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        [center addObserverForName:NSWindowWillEnterFullScreenNotification object:win queue:nil usingBlock:^(NSNotification *n) { (void)n; full = true; }];
        [center addObserverForName:NSWindowDidExitFullScreenNotification object:win queue:nil usingBlock:^(NSNotification *n) { (void)n; full = false; }];
        for (NSNotificationName moved in @[NSWindowDidMoveNotification, NSWindowDidResizeNotification]) {
            [center addObserverForName:moved object:win queue:nil usingBlock:^(NSNotification *n) {
                if (!full) [kept setObject:((NSWindow *)n.object).stringWithSavedFrame forKey:key];
            }];
        }
    }
}

// --- Numbers ------------------------------------------------------------------

// Writes `n` as `locale` does, or as the user has it set in System Settings when
// that is empty. The formatter is made anew each time, which takes microseconds:
// one that is kept would keep the settings it was made with.
uint64_t shrike_format_count(uint64_t n, const uint8_t *locale, size_t locale_len, uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSNumberFormatter *format = [NSNumberFormatter new];
        format.numberStyle = NSNumberFormatterDecimalStyle;
        if (locale_len) format.locale = [NSLocale localeWithLocaleIdentifier:[[NSString alloc] initWithBytes:locale length:locale_len encoding:NSUTF8StringEncoding]];
        NSData *text = [[format stringFromNumber:@(n)] dataUsingEncoding:NSUTF8StringEncoding];
        if (text.length > cap) return 0;
        [text getBytes:out length:text.length];
        return text.length;
    }
}

// For the tests: what is allocated now, and the memory of this process as Activity
// Monitor shows it. That has also what was freed and is kept for later.
uint64_t shrike_heap_live(void) {
    malloc_statistics_t s;
    malloc_zone_statistics(NULL, &s);
    return s.size_in_use;
}

uint64_t shrike_memory_used(void) {
    task_vm_info_data_t info;
    mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &n) != KERN_SUCCESS) return 0;
    return info.phys_footprint;
}
