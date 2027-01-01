// Updates: what they need of macOS. When to look for one, and what to do with what was
// found, is decided in `app/updates.blood`.
#import <AppKit/AppKit.h>
#import <CommonCrypto/CommonDigest.h>
#import <CoreServices/CoreServices.h>
#import <Security/Security.h>
#include <crt_externs.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <notify.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/file.h>
#include <sys/event.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <unistd.h>
#include "mac.h"
#include "monocypher/monocypher-ed25519.h"
#include "update_key.h"

static NSString *const BUNDLE_ID = @"local.shrike.editor";
// Beside the app, so that it can take the app's place at once. What is in there goes
// with it. The mark in it tells it from a folder that someone else has called so.
static NSString *const WORK_PREFIX = @".Shrike-update-";
static NSString *const WORK_MARK = @".made-by-shrike";
// Far more than the app ever had, and little enough to read whole.
enum { MOST_BYTES = 100 * 1024 * 1024 };

static const uint8_t update_key[32] = SHRIKE_UPDATE_KEY;

// --- One job at a time, beside the loop --------------------------------------

// What a job found out, as text for `app/updates.blood`. Everything in it may be
// touched from two threads, so that is done under its lock.
@interface ShrikeJob : NSObject <NSURLSessionDataDelegate>
@property (atomic) uint32_t percent;
@property (nonatomic) NSString *answer;
@property (nonatomic) bool cancelled;
// The copy of the app that it has unpacked, until someone takes it over.
@property (nonatomic) NSString *staged;
// Of a transfer.
@property (nonatomic) NSURLSessionDataTask *transfer;
@property (nonatomic) NSMutableData *body;
@property (nonatomic) NSString *path, *part;
@property (nonatomic) NSFileHandle *file;
@property (nonatomic) uint64_t limit, got;
@property (nonatomic) NSString *trouble;
@end

// The loop's; no other thread looks at it.
static ShrikeJob *job;

static void discard(NSString *staged);

@implementation ShrikeJob

- (void)finish:(NSString *)answer {
    @synchronized (self) {
        if (self.cancelled) discard(self.staged);
        self.answer = answer;
    }
    shrike_wake_loop();
}

- (void)cancel {
    @synchronized (self) {
        self.cancelled = true;
        if (self.answer) discard(self.staged);
    }
    [self.transfer cancel];
}

// --- Fetching ---

// Updates come from GitHub and from where it keeps the files, and from nowhere else.
static bool is_allowed(NSURL *url) {
    NSSet<NSString *> *hosts = [NSSet setWithObjects:@"api.github.com", @"github.com", @"objects.githubusercontent.com", @"release-assets.githubusercontent.com", nil];
    return [url.scheme.lowercaseString isEqualToString:@"https"] && url.host && [hosts containsObject:url.host.lowercaseString] && !url.user && (!url.port || url.port.intValue == 443);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))go_on {
    (void)session; (void)task; (void)response;
    go_on(is_allowed(request.URL) ? request : nil);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))go_on {
    (void)session; (void)task;
    if (response.expectedContentLength > (int64_t)self.limit) self.trouble = @"large";
    else if (self.path && ((NSHTTPURLResponse *)response).statusCode == 200) {
        // Its name is its own: a cancelled transfer may still be tidying up.
        self.part = [NSString stringWithFormat:@"%@.part-%@", self.path, NSUUID.UUID.UUIDString];
        [NSFileManager.defaultManager createDirectoryAtPath:self.path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        int fd = open(self.part.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL, 0600);
        if (fd < 0) self.trouble = @"disk";
        else self.file = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
    }
    go_on(self.trouble ? NSURLSessionResponseCancel : NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    (void)session;
    self.got += data.length;
    if (self.got > self.limit) self.trouble = @"large";
    else if (!self.path) [self.body appendData:data];
    else if (self.file && ![self.file writeData:data error:nil]) self.trouble = @"disk";
    if (self.trouble) return [task cancel];
    int64_t all = task.response.expectedContentLength;
    uint32_t now = all > 0 ? (uint32_t)MIN(self.got * 100 / (uint64_t)all, 100) : 0;
    if (now == self.percent) return;
    self.percent = now;
    shrike_wake_loop();
}

// How many seconds GitHub wants to be left alone, 0 when it does not say.
static uint64_t wait_of(NSHTTPURLResponse *response) {
    NSInteger after = [response valueForHTTPHeaderField:@"Retry-After"].integerValue;
    if (after <= 0 && [[response valueForHTTPHeaderField:@"X-RateLimit-Remaining"] isEqualToString:@"0"]) {
        after = [response valueForHTTPHeaderField:@"X-RateLimit-Reset"].integerValue - (NSInteger)time(NULL);
    }
    return after > 0 ? (uint64_t)after : 0;
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    [session finishTasksAndInvalidate];
    NSHTTPURLResponse *response = (NSHTTPURLResponse *)task.response;
    if (self.file && ![self.file closeAndReturnError:nil]) self.trouble = @"disk";
    bool has_all = !self.trouble && !error;
    if (self.part) {
        const char *part = self.part.fileSystemRepresentation;
        if (has_all && rename(part, self.path.fileSystemRepresentation) != 0) self.trouble = @"disk";
        if (!has_all || self.trouble) unlink(part);
    }
    if (!self.trouble && error) {
        NSNumber *why = error.userInfo[NSURLErrorNetworkUnavailableReasonKey];
        self.trouble = why && why.integerValue == NSURLErrorNetworkUnavailableReasonConstrained ? @"low data" : @"network";
    }
    if (self.trouble) return [self finish:self.trouble];
    NSString *etag = [response valueForHTTPHeaderField:@"ETag"] ?: @"";
    NSString *body = self.path ? @"" : [[NSString alloc] initWithData:self.body encoding:NSUTF8StringEncoding] ?: @"";
    [self finish:[NSString stringWithFormat:@"%ld\n%@\n%llu\n%@", (long)response.statusCode, etag, wait_of(response), body]];
}
@end

// Fetches `url`, into the file `path` or, when that is empty, into the answer: on lines of
// their own the HTTP status, the ETag and for how many seconds not to ask again, then the
// text. Or only a word: "network", "low data", "large" or "disk". A `polite` one does not
// use a network in Low Data Mode.
void shrike_fetch(const uint8_t *url, size_t url_len, const uint8_t *etag, size_t etag_len, const uint8_t *path, size_t path_len, uint64_t limit, bool polite, const uint8_t *version, size_t version_len) {
    @autoreleasepool {
        job = [ShrikeJob new];
        job.limit = limit;
        job.body = [NSMutableData data];
        if (path_len) job.path = shrike_str(path, path_len);
        NSURL *from = [NSURL URLWithString:shrike_str(url, url_len)];
        if (!from || !is_allowed(from)) return [job finish:@"network"];
        NSURLSessionConfiguration *how = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        how.timeoutIntervalForRequest = 60;
        how.timeoutIntervalForResource = 30 * 60;
        how.allowsConstrainedNetworkAccess = !polite;
        NSMutableURLRequest *ask = [NSMutableURLRequest requestWithURL:from cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:60];
        [ask setValue:[@"Shrike/" stringByAppendingString:shrike_str(version, version_len)] forHTTPHeaderField:@"User-Agent"];
        [ask setValue:path_len ? @"*/*" : @"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
        if (etag_len) [ask setValue:shrike_str(etag, etag_len) forHTTPHeaderField:@"If-None-Match"];
        // The session holds on to its delegate until it is over.
        job.transfer = [[NSURLSession sessionWithConfiguration:how delegate:job delegateQueue:nil] dataTaskWithRequest:ask];
        [job.transfer resume];
    }
}

uint32_t shrike_job_percent(void) { return job.percent; }

// 0 while the job goes on; else how long its answer is.
size_t shrike_answer_len(void) {
    ShrikeJob *now = job;
    if (!now) return 0;
    @synchronized (now) { return [now.answer lengthOfBytesUsingEncoding:NSUTF8StringEncoding]; }
}

// With this the job is over, and what it has unpacked belongs to who asked.
size_t shrike_take_answer(uint8_t *out, size_t cap) {
    @autoreleasepool {
        ShrikeJob *done = job;
        job = nil;
        return done ? shrike_give(done.answer, out, cap) : 0;
    }
}

void shrike_cancel_job(void) {
    [job cancel];
    job = nil;
}

// --- Checking what came ------------------------------------------------------

// Whether the zip at `path` is the one that its maker signed: "" or what is wrong. Beside
// it are "….sha256" as `shasum` writes it and "….sig", the Ed25519 signature in Base64.
// The sum only tells a broken transfer from a file that someone else has made. `signed_zip`
// gets what was checked, as the file may change after this.
static NSString *check_zip(NSString *path, const uint8_t key[32], NSData **signed_zip) {
    NSDictionary *about = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
    if (!about || about.fileSize == 0 || about.fileSize > MOST_BYTES) return @"missing";
    NSData *zip = [NSData dataWithContentsOfFile:path];
    NSString *sum = [NSString stringWithContentsOfFile:[path stringByAppendingString:@".sha256"] encoding:NSUTF8StringEncoding error:nil];
    NSString *sig = [NSString stringWithContentsOfFile:[path stringByAppendingString:@".sig"] encoding:NSUTF8StringEncoding error:nil];
    if (!zip || !sum || !sig) return @"missing";

    uint8_t digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(zip.bytes, (CC_LONG)zip.length, digest);
    NSMutableString *hex = [NSMutableString string];
    for (size_t i = 0; i < sizeof digest; i++) [hex appendFormat:@"%02x", digest[i]];
    NSString *first = [sum componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].firstObject;
    if (![first.lowercaseString isEqualToString:hex]) return @"sum";

    NSData *signature = [[NSData alloc] initWithBase64EncodedString:[sig stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] options:0];
    if (signature.length != 64 || crypto_ed25519_check(signature.bytes, key, zip.bytes, zip.length) != 0) return @"signature";
    if (signed_zip) *signed_zip = zip;
    return @"";
}

void shrike_check(const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSString *zip = shrike_str(path, len);
        ShrikeJob *mine = job = [ShrikeJob new];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            @autoreleasepool {
                NSString *wrong = check_zip(zip, update_key, NULL);
                if ([wrong isEqualToString:@"signature"]) NSLog(@"The update %@ has a wrong signature and is not installed.", zip.lastPathComponent);
                [mine finish:wrong.length ? wrong : @"ok"];
            }
        });
    }
}

static NSDictionary *info_of(NSString *app) {
    return [NSDictionary dictionaryWithContentsOfURL:[NSURL fileURLWithPath:[app stringByAppendingPathComponent:@"Contents/Info.plist"]] error:nil];
}

static NSString *program_in(NSString *app) { return [app stringByAppendingPathComponent:@"Contents/MacOS/Shrike"]; }

static bool is_version(NSString *app, NSString *version) {
    NSDictionary *info = info_of(app);
    return [info[@"CFBundleIdentifier"] isEqual:BUNDLE_ID] && [info[@"CFBundleShortVersionString"] isEqual:version];
}

// Whether `app` is a whole Shrike of just this version that runs here: "" or what is
// wrong. An older one is signed as well, so the version is looked at too.
static NSString *check_app(NSString *app, NSString *version) {
    struct stat at;
    if (lstat(app.fileSystemRepresentation, &at) != 0 || !S_ISDIR(at.st_mode)) return @"broken";
    if (lstat(program_in(app).fileSystemRepresentation, &at) != 0 || !S_ISREG(at.st_mode) || !(at.st_mode & S_IXUSR)) return @"broken";
    NSDictionary *info = info_of(app);
    if (![info[@"CFBundleIdentifier"] isEqual:BUNDLE_ID] || ![info[@"CFBundleExecutable"] isEqual:@"Shrike"]) return @"broken";
    if (![info[@"CFBundleShortVersionString"] isEqual:version]) return @"version";
    NSArray<NSString *> *least = [[info[@"LSMinimumSystemVersion"] description] componentsSeparatedByString:@"."];
    NSOperatingSystemVersion needed = { least.count > 0 ? least[0].integerValue : 0, least.count > 1 ? least[1].integerValue : 0, least.count > 2 ? least[2].integerValue : 0 };
    if (![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:needed]) return @"system";

    SecStaticCodeRef code = NULL;
    if (SecStaticCodeCreateWithPath((__bridge CFURLRef)[NSURL fileURLWithPath:app], kSecCSDefaultFlags, &code) != errSecSuccess) return @"broken";
    OSStatus valid = SecStaticCodeCheckValidity(code, kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode, NULL);
    CFRelease(code);
    return valid == errSecSuccess ? @"" : @"broken";
}

// --- Where the app is --------------------------------------------------------

// The bundle that this program runs from, nil for a bare one.
static NSString *app_path(void) {
    NSString *program = NSBundle.mainBundle.executablePath.stringByResolvingSymlinksInPath;
    NSString *contents = program.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent;
    NSString *app = contents.stringByDeletingLastPathComponent;
    return [contents.lastPathComponent isEqualToString:@"Contents"] && [app.pathExtension isEqualToString:@"app"] ? app : nil;
}

size_t shrike_app_path(uint8_t *out, size_t cap) {
    @autoreleasepool { return shrike_give(app_path() ?: @"", out, cap); }
}

// Whether the `version` that runs from `app` can be replaced there. `Place` in
// `state/updates.blood` has the same numbers.
enum { FINE, NO_BUNDLE, DOWNLOADS, TRANSLOCATED, READ_ONLY, LOCKED, REPLACED };
static uint32_t place_of(NSString *app, NSString *downloads, NSString *version) {
    if (!app) return NO_BUNDLE;
    // macOS runs an app that was downloaded and never moved from a copy that only it knows.
    if ([app containsString:@"/AppTranslocation/"]) return TRANSLOCATED;
    // Moved or replaced since it was started.
    if (!is_version(app, version)) return REPLACED;
    if (downloads && [app.stringByResolvingSymlinksInPath hasPrefix:[downloads.stringByResolvingSymlinksInPath stringByAppendingString:@"/"]]) return DOWNLOADS;
    NSString *folder = app.stringByDeletingLastPathComponent;
    struct statfs disk;
    if (statfs(folder.fileSystemRepresentation, &disk) != 0 || disk.f_flags & MNT_RDONLY) return READ_ONLY;
    NSNumber *swaps = nil;
    [[NSURL fileURLWithPath:folder] getResourceValue:&swaps forKey:NSURLVolumeSupportsSwapRenamingKey error:nil];
    if (!swaps.boolValue) return READ_ONLY;
    if (access(folder.fileSystemRepresentation, R_OK | W_OK) != 0 || access(app.fileSystemRepresentation, W_OK) != 0) return LOCKED;
    return FINE;
}

uint32_t shrike_place(const uint8_t *version, size_t len) {
    @autoreleasepool {
        return place_of(app_path(), NSSearchPathForDirectoriesInDomains(NSDownloadsDirectory, NSUserDomainMask, YES).firstObject, shrike_str(version, len));
    }
}

// --- Unpacking ---------------------------------------------------------------

// Whether `work` is a folder that an update has made.
static bool is_work(NSString *work) {
    struct stat at;
    return [work.lastPathComponent hasPrefix:WORK_PREFIX] && lstat(work.fileSystemRepresentation, &at) == 0 && S_ISDIR(at.st_mode) && at.st_uid == getuid()
        && lstat([work stringByAppendingPathComponent:WORK_MARK].fileSystemRepresentation, &at) == 0 && S_ISREG(at.st_mode);
}

// Removes the folder that `staged` was unpacked into, and nothing else.
static void discard(NSString *staged) {
    NSString *work = staged.stringByDeletingLastPathComponent;
    if (is_work(work)) [NSFileManager.defaultManager removeItemAtPath:work error:nil];
}

void shrike_discard(const uint8_t *staged, size_t len) {
    @autoreleasepool { discard(shrike_str(staged, len)); }
}

// What an update left here that never came to its end, like one the power went out on.
static void tidy(NSString *folder) {
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]) {
        NSString *work = [folder stringByAppendingPathComponent:name];
        struct stat at;
        if (is_work(work) && lstat(work.fileSystemRepresentation, &at) == 0 && time(NULL) - at.st_mtime > 24 * 60 * 60) [NSFileManager.defaultManager removeItemAtPath:work error:nil];
    }
}

// Unpacks the zip beside `app` and checks both. `mine` gets where the copy is. Answers "ok"
// or what is wrong, and then nothing is left.
static NSString *unpack(NSString *zip, NSString *version, NSString *app, const uint8_t key[32], ShrikeJob *mine) {
    mine.percent = 10;
    NSData *data = nil;
    NSString *wrong = check_zip(zip, key, &data);
    if (wrong.length) return wrong;
    mine.percent = 35;
    shrike_wake_loop();

    NSString *folder = app.stringByDeletingLastPathComponent;
    tidy(folder);
    char work[PATH_MAX];
    snprintf(work, sizeof work, "%s/%sXXXXXX", folder.fileSystemRepresentation, WORK_PREFIX.UTF8String);
    if (!mkdtemp(work)) return @"disk";
    NSString *into = [NSFileManager.defaultManager stringWithFileSystemRepresentation:work length:strlen(work)];
    NSString *staged = [into stringByAppendingPathComponent:@"Shrike.app"];
    if (![NSData.data writeToFile:[into stringByAppendingPathComponent:WORK_MARK] atomically:NO]) {
        rmdir(work);
        return @"disk";
    }
    // What was checked, and not what the file says by now.
    NSString *copy = [into stringByAppendingPathComponent:@"Shrike.zip"];
    if (![data writeToFile:copy atomically:NO]) {
        discard(staged);
        return @"disk";
    }

    NSTask *ditto = [NSTask new];
    ditto.executableURL = [NSURL fileURLWithPath:@"/usr/bin/ditto"];
    ditto.arguments = @[@"-x", @"-k", copy, into];
    ditto.standardInput = ditto.standardOutput = ditto.standardError = NSFileHandle.fileHandleWithNullDevice;
    bool done = [ditto launchAndReturnError:nil];
    if (done) [ditto waitUntilExit];
    NSSet *whole = [NSSet setWithObjects:WORK_MARK, @"Shrike.app", nil];
    if (!done || ditto.terminationStatus != 0 || unlink(copy.fileSystemRepresentation) != 0) wrong = @"disk";
    else if (![whole isEqualToSet:[NSSet setWithArray:[NSFileManager.defaultManager contentsOfDirectoryAtPath:into error:nil] ?: @[]]]) wrong = @"broken";
    mine.percent = 70;
    shrike_wake_loop();
    if (!wrong.length) wrong = check_app(staged, version);
    if (wrong.length) {
        discard(staged);
        return wrong;
    }
    mine.percent = 100;
    mine.staged = staged;
    return @"ok";
}

// Answers "ok" and, on a second line, where the new app is, or what is wrong.
void shrike_unpack(const uint8_t *path, size_t path_len, const uint8_t *version, size_t version_len) {
    @autoreleasepool {
        NSString *zip = shrike_str(path, path_len), *wanted = shrike_str(version, version_len), *app = app_path();
        ShrikeJob *mine = job = [ShrikeJob new];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            @autoreleasepool {
                NSString *says = app ? unpack(zip, wanted, app, update_key, mine) : @"broken";
                [mine finish:mine.staged ? [NSString stringWithFormat:@"%@\n%@", says, mine.staged] : says];
            }
        });
    }
}

// --- Taking the app's place --------------------------------------------------

// The running app cannot be replaced by itself, so it starts itself once more, as this:
// `Shrike --shrike-install <process> <app> <new app> <token> <version> <new version>`. That
// waits for the first to end, lets the two apps change places and starts the new one. Only
// when that says that it is up does the old one go; if it does not, they change back.
static const char INSTALL[] = "--shrike-install";

// How long to wait for the old app to end and for the new one to have its window.
enum { PATIENCE = 30 };

static bool start_program(const char *program, char *const args[], pid_t *pid) {
    posix_spawn_file_actions_t files = NULL;
    posix_spawnattr_t attr = NULL;
    int bad = posix_spawn_file_actions_init(&files);
    bad |= posix_spawnattr_init(&attr);
    for (int fd = STDIN_FILENO; fd <= STDERR_FILENO; fd++) bad |= posix_spawn_file_actions_addopen(&files, fd, "/dev/null", O_RDWR, 0);
    bad |= posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETSID);
    bool ok = bad == 0 && posix_spawn(pid, program, &files, &attr, args, *_NSGetEnviron()) == 0;
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&files);
    return ok;
}

// Has `staged` take this app's place as soon as this process has ended. False when that
// could not be started.
bool shrike_install(const uint8_t *staged, size_t staged_len, const uint8_t *token, size_t token_len, const uint8_t *from, size_t from_len, const uint8_t *to, size_t to_len) {
    @autoreleasepool {
        NSString *app = app_path();
        if (!app) return false;
        NSString *program = NSBundle.mainBundle.executablePath.stringByResolvingSymlinksInPath;
        char me[16];
        snprintf(me, sizeof me, "%d", getpid());
        char *args[] = { (char *)program.fileSystemRepresentation, (char *)INSTALL, me, (char *)app.fileSystemRepresentation, (char *)shrike_str(staged, staged_len).fileSystemRepresentation, (char *)shrike_str(token, token_len).UTF8String, (char *)shrike_str(from, from_len).UTF8String, (char *)shrike_str(to, to_len).UTF8String, NULL };
        pid_t pid = 0;
        return start_program(program.fileSystemRepresentation, args, &pid);
    }
}

static bool change_places(NSString *a, NSString *b) { return renamex_np(a.fileSystemRepresentation, b.fileSystemRepresentation, RENAME_SWAP) == 0; }

// UNTOUCHED: macOS did not allow it. OTHER: another update was faster, and there is its app.
// SPOILED: the new app is not what was unpacked.
enum { UPDATED = 1, PUT_BACK = 2, UNTOUCHED = 3, STUCK = 4, OTHER = 5, SPOILED = 6 };

static uint32_t swap_apps(NSString *app, NSString *from, NSString *staged, NSString *to, bool (^starts)(void)) {
    if (!is_version(app, from)) return OTHER;
    NSString *work = staged.stringByDeletingLastPathComponent;
    if (!is_work(work) || check_app(staged, to).length) return SPOILED;
    // Once the old app is in there, no update may tidy it up, whatever happens to this
    // process: so the mark goes first, and comes back when that app is of no use.
    NSString *mark = [work stringByAppendingPathComponent:WORK_MARK];
    if (unlink(mark.fileSystemRepresentation) != 0) return UNTOUCHED;
    uint32_t went = !change_places(staged, app) ? UNTOUCHED : starts() ? UPDATED : change_places(staged, app) ? PUT_BACK : STUCK;
    if (went != STUCK) close(open(mark.fileSystemRepresentation, O_WRONLY | O_CREAT | O_CLOEXEC, 0600));
    return went;
}

// Two Shrikes with different configs may update the same app. One after the other, and the
// second finds that it is another version by then. Gives -1 when it does not get its turn.
static int take_turn(NSString *folder, int seconds) {
    int turn = open(folder.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (turn < 0) return -1;
    for (int i = 0; flock(turn, LOCK_EX | LOCK_NB) != 0; i++) {
        if (i >= seconds * 20 || (errno != EWOULDBLOCK && errno != EINTR)) {
            close(turn);
            return -1;
        }
        usleep(50 * 1000);
    }
    return turn;
}

// Puts `staged`, which is version `to`, where `app` is, if that is still version `from`.
// `starts` starts that and tells whether it came up. Waits for its turn for `seconds`.
static uint32_t take_place(NSString *app, NSString *from, NSString *staged, NSString *to, int seconds, bool (^starts)(void)) {
    int turn = take_turn(app.stringByDeletingLastPathComponent, seconds);
    uint32_t went = turn < 0 ? UNTOUCHED : swap_apps(app, from, staged, to, starts);
    // When it cannot go back, the old app is the only one that works, and stays.
    if (went != STUCK) discard(staged);
    if (turn >= 0) close(turn);
    return went;
}

static bool is_running(pid_t pid) {
    // One that this process started itself stays around until it is asked for.
    (void)waitpid(pid, NULL, WNOHANG);
    return kill(pid, 0) == 0;
}

static bool wait_for_end(pid_t pid, int seconds) {
    for (int i = 0; i < seconds * 50; i++) {
        if (!is_running(pid)) return true;
        usleep(20 * 1000);
    }
    return !is_running(pid);
}

// Opens `app` the way Finder does: so it comes to the front, and macOS asks for it and not
// for the one that started it when it wants to read a folder. 0 when it did not start.
static pid_t open_app(NSString *app, NSString *flag) {
    NSURL *url = [NSURL fileURLWithPath:app];
    LSRegisterURL((__bridge CFURLRef)url, true);
    NSWorkspaceOpenConfiguration *how = NSWorkspaceOpenConfiguration.configuration;
    how.createsNewApplicationInstance = YES;
    how.arguments = @[flag];
    how.addsToRecentItems = NO;
    NSString *config = NSProcessInfo.processInfo.environment[@"XDG_CONFIG_HOME"];
    if (config) how.environment = @{ @"XDG_CONFIG_HOME": config };
    // An answer that comes too late must not get in the way of the second try. What it has
    // started then finds the other one running and ends.
    NSObject *lock = [NSObject new];
    __block bool gave_up = false;
    __block pid_t pid = 0;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [NSWorkspace.sharedWorkspace openApplicationAtURL:url configuration:how completionHandler:^(NSRunningApplication *opened, NSError *error) {
        if (error) NSLog(@"Shrike could not be opened after an update: %@", error);
        @synchronized (lock) { if (!gave_up) pid = opened.processIdentifier; }
        dispatch_semaphore_signal(done);
    }];
    (void)dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, PATIENCE * NSEC_PER_SEC));
    @synchronized (lock) {
        gave_up = true;
        if (pid > 0) return pid;
    }
    // Better one that macOS takes for a part of this process than none.
    char *args[] = { (char *)program_in(app).fileSystemRepresentation, (char *)flag.UTF8String, NULL };
    pid_t own = 0;
    return start_program(args[0], args, &own) ? own : 0;
}

static NSString *signal_name(NSString *token) { return [@"local.shrike.updated." stringByAppendingString:token]; }

// The new app is up, its window is there.
void shrike_say_updated(const uint8_t *token, size_t len) {
    @autoreleasepool { notify_post(signal_name(shrike_str(token, len)).UTF8String); }
}

// Starts the new app and waits until it says so itself. It is ended only when it never had
// a window, so nobody can have written anything in it.
static bool comes_up(NSString *app, NSString *token) {
    int listening = 0, called = 0;
    if (notify_register_check(signal_name(token).UTF8String, &listening) != NOTIFY_STATUS_OK) return false;
    // The first answer is always yes.
    notify_check(listening, &called);
    called = 0;
    pid_t pid = open_app(app, [@"--shrike-updated=" stringByAppendingString:token]);
    for (int i = 0; pid > 0 && !called && i < PATIENCE * 20; i++) {
        bool lives = is_running(pid);
        usleep(50 * 1000);
        notify_check(listening, &called);
        if (!lives) break;
    }
    if (!called && pid > 0 && is_running(pid)) {
        kill(pid, SIGKILL);
        wait_for_end(pid, 5);
    }
    notify_cancel(listening);
    return called != 0;
}

// Whether this process was started for that; by then it is done.
bool shrike_run_installer(void) {
    @autoreleasepool {
        char **args = *_NSGetArgv();
        if (*_NSGetArgc() != 8 || strcmp(args[1], INSTALL) != 0) return false;
        pid_t old = atoi(args[2]);
        NSString *app = @(args[3]), *staged = @(args[4]), *token = @(args[5]), *from = @(args[6]), *to = @(args[7]);
        if (old <= 0 || !wait_for_end(old, PATIENCE)) {
            discard(staged);
            return true;
        }
        uint32_t went = take_place(app, from, staged, to, 3 * PATIENCE, ^{ return comes_up(app, token); });
        // When nothing could be moved it is macOS that does not allow it, not the new version.
        NSString *flag = went == UNTOUCHED ? @"--shrike-update-blocked=" : went == OTHER ? @"--shrike-updated=" : @"--shrike-update-failed=";
        if (went != UPDATED) (void)open_app(went == STUCK ? staged : app, [flag stringByAppendingString:token]);
        return true;
    }
}

// --- Small things ------------------------------------------------------------

// Seconds since 1970. Unlike the clock of the loop it goes on while the Mac sleeps.
uint64_t shrike_clock(void) { return (uint64_t)time(NULL); }

size_t shrike_token(uint8_t *out, size_t cap) {
    @autoreleasepool {
        uint32_t r[4];
        arc4random_buf(r, sizeof r);
        return shrike_give([NSString stringWithFormat:@"%08x%08x%08x%08x", r[0], r[1], r[2], r[3]], out, cap);
    }
}

// For the tests: the same with a key and places of their own, one step after the other.
bool shrike_try_allowed(const uint8_t *url, size_t len) {
    @autoreleasepool { return is_allowed([NSURL URLWithString:shrike_str(url, len)]); }
}

uint32_t shrike_try_place(const uint8_t *app, size_t app_len, const uint8_t *downloads, size_t downloads_len, const uint8_t *version, size_t version_len) {
    @autoreleasepool { return place_of(app_len ? shrike_str(app, app_len) : nil, shrike_str(downloads, downloads_len), shrike_str(version, version_len)); }
}

size_t shrike_try_check(const uint8_t *zip, size_t zip_len, const uint8_t *key, size_t key_len, uint8_t *out, size_t cap) {
    @autoreleasepool { return key_len == 32 ? shrike_give(check_zip(shrike_str(zip, zip_len), key, NULL), out, cap) : 0; }
}

size_t shrike_try_unpack(const uint8_t *zip, size_t zip_len, const uint8_t *key, size_t key_len, const uint8_t *version, size_t version_len, const uint8_t *app, size_t app_len, uint8_t *out, size_t cap) {
    @autoreleasepool {
        ShrikeJob *mine = [ShrikeJob new];
        NSString *says = key_len == 32 ? unpack(shrike_str(zip, zip_len), shrike_str(version, version_len), shrike_str(app, app_len), key, mine) : @"";
        return shrike_give(mine.staged ?: says, out, cap);
    }
}

// `how`: 0 the new app does not start, 1 it does, 2 it does not and the folder cannot be
// written any more, 3 another update has its turn.
uint32_t shrike_try_take_place(const uint8_t *app, size_t app_len, const uint8_t *from, size_t from_len, const uint8_t *staged, size_t staged_len, const uint8_t *to, size_t to_len, uint32_t how) {
    @autoreleasepool {
        NSString *folder = shrike_str(app, app_len).stringByDeletingLastPathComponent;
        int other = how == 3 ? take_turn(folder, 0) : -1;
        uint32_t went = take_place(shrike_str(app, app_len), shrike_str(from, from_len), shrike_str(staged, staged_len), shrike_str(to, to_len), 0, ^bool {
            // Nobody else may have a turn meanwhile.
            int second = take_turn(folder, 0);
            if (second >= 0) close(second);
            if (how == 2) chmod(folder.fileSystemRepresentation, 0400);
            return how == 1 && second < 0;
        });
        chmod(folder.fileSystemRepresentation, 0700);
        if (other >= 0) close(other);
        return went;
    }
}

bool shrike_try_make_old(const uint8_t *folder, size_t len) {
    struct timeval then[2] = { { time(NULL) - 48 * 60 * 60, 0 }, { time(NULL) - 48 * 60 * 60, 0 } };
    @autoreleasepool { return utimes(shrike_str(folder, len).fileSystemRepresentation, then) == 0; }
}

static uint32_t run_tool(NSArray<NSString *> *words) {
    NSTask *tool = [NSTask new];
    tool.executableURL = [NSURL fileURLWithPath:words[0]];
    tool.arguments = [words subarrayWithRange:NSMakeRange(1, words.count - 1)];
    tool.standardInput = tool.standardOutput = tool.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![tool launchAndReturnError:nil]) return 127;
    [tool waitUntilExit];
    return (uint32_t)tool.terminationStatus;
}

// Packs a small app of `version` into the folder `into`, signed with the key that belongs to
// `seed`. With a flaw: 1 a file changed after codesign, 2 something beside the app,
// 3 another app, 4 for a later macOS, 5 no program.
bool shrike_try_pack(const uint8_t *into, size_t into_len, const uint8_t *version, size_t version_len, const uint8_t *seed, size_t seed_len, uint32_t flaw) {
    @autoreleasepool {
        NSFileManager *files = NSFileManager.defaultManager;
        NSString *folder = shrike_str(into, into_len), *number = shrike_str(version, version_len);
        NSString *content = [folder stringByAppendingPathComponent:@"content"], *app = [content stringByAppendingPathComponent:@"Shrike.app"];
        NSString *zip = [folder stringByAppendingFormat:@"/Shrike-%@.zip", number];
        NSString *notes = [app stringByAppendingPathComponent:@"Contents/Resources/notes.txt"];
        for (NSString *dir in @[@"Contents/MacOS", @"Contents/Resources"]) [files createDirectoryAtPath:[app stringByAppendingPathComponent:dir] withIntermediateDirectories:YES attributes:nil error:nil];
        [@"one" writeToFile:notes atomically:NO encoding:NSUTF8StringEncoding error:nil];
        [files copyItemAtPath:@"/usr/bin/true" toPath:program_in(app) error:nil];
        NSDictionary *info = @{ @"CFBundleIdentifier": flaw == 3 ? @"com.example.other" : BUNDLE_ID, @"CFBundleExecutable": @"Shrike", @"CFBundleShortVersionString": number, @"LSMinimumSystemVersion": flaw == 4 ? @"99.0" : @"15.0", @"CFBundlePackageType": @"APPL" };
        [info writeToURL:[NSURL fileURLWithPath:[app stringByAppendingPathComponent:@"Contents/Info.plist"]] error:nil];
        if (run_tool(@[@"/usr/bin/codesign", @"--force", @"--sign", @"-", app]) != 0) return false;
        if (flaw == 1) [@"two" writeToFile:notes atomically:NO encoding:NSUTF8StringEncoding error:nil];
        if (flaw == 2) [@"more" writeToFile:[content stringByAppendingPathComponent:@"more.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
        if (flaw == 5) [files moveItemAtPath:program_in(app) toPath:[program_in(app) stringByAppendingString:@"2"] error:nil];
        if (run_tool(@[@"/usr/bin/ditto", @"-c", @"-k", content, zip]) != 0) return false;

        NSData *data = [NSData dataWithContentsOfFile:zip];
        uint8_t own[32], secret[64], known[32], signature[64], digest[CC_SHA256_DIGEST_LENGTH];
        if (seed_len != sizeof own || !data) return false;
        memcpy(own, seed, sizeof own);
        crypto_ed25519_key_pair(secret, known, own);
        crypto_ed25519_sign(signature, secret, data.bytes, data.length);
        CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
        NSMutableString *hex = [NSMutableString string];
        for (size_t i = 0; i < sizeof digest; i++) [hex appendFormat:@"%02x", digest[i]];
        [[hex stringByAppendingFormat:@"  Shrike-%@.zip\n", number] writeToFile:[zip stringByAppendingString:@".sha256"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
        return [[[NSData dataWithBytes:signature length:64] base64EncodedStringWithOptions:0] writeToFile:[zip stringByAppendingString:@".sig"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
    }
}
