/*
    Copyright (c) 2003-2026, Sveinbjorn Thordarson <sveinbjorn@sveinbjorn.org>
    All rights reserved.

    Redistribution and use in source and binary forms, with or without modification,
    are permitted provided that the following conditions are met:

    1. Redistributions of source code must retain the above copyright notice, this
    list of conditions and the following disclaimer.

    2. Redistributions in binary form must reproduce the above copyright notice, this
    list of conditions and the following disclaimer in the documentation and/or other
    materials provided with the distribution.

    3. Neither the name of the copyright holder nor the names of its contributors may
    be used to endorse or promote products derived from this software without specific
    prior written permission.

    THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
    ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
    WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.
    IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT,
    INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT
    NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
    PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
    WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
    ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
    POSSIBILITY OF SUCH DAMAGE.
*/

#import "NSWorkspace+Additions.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@implementation NSWorkspace (Additions)

#pragma mark - Handler apps

- (NSArray<NSString*> *)handlerApplicationsForFile:(NSString *)filePath {
    NSURL *url = [NSURL fileURLWithPath:filePath];
    NSArray<NSURL*> *applications = (NSArray<NSURL*> *)CFBridgingRelease(LSCopyApplicationURLsForURL((__bridge CFURLRef)url, kLSRolesAll));
    if (applications == nil || [applications count] == 0) {
        return @[];
    }
    
    NSMutableArray<NSString*> *appPaths = [NSMutableArray new];
    for (NSURL *appURL in applications) {
        NSString *appPath = [appURL path];
        if (appPath) {
            [appPaths addObject:appPath];
        }
    }
    return [appPaths copy]; // Return immutable copy
}

- (NSString * _Nullable)defaultHandlerApplicationForFile:(NSString *)filePath {
    NSURL *fileURL = [NSURL fileURLWithPath:filePath];
    NSURL *appURL = [[NSWorkspace sharedWorkspace] URLForApplicationToOpenURL:fileURL];
    return [appURL path];
}

// Generate Open With menu for a given file. If no target and action are provided, we use our own.
// If no menu is supplied as parameter, a new menu is created and returned.
- (NSMenu * _Nullable)openWithMenuForFile:(NSString *)path target:(id __nullable)targetParam action:(SEL __nullable)selParam menu:(NSMenu * __nullable)menu {
    [menu removeAllItems];
    
    NSMenuItem *noneMenuItem = [[NSMenuItem alloc] initWithTitle:@"<None>" action:nil keyEquivalent:@""];
    if (!path || [self canRevealFileAtPath:path] == NO) {
        [menu addItem:noneMenuItem];
        return menu;
    }
    
    id targ = targetParam != nil ? targetParam : self;
    SEL sel = selParam != nil ? selParam : @selector(_openWith:);
    
    NSMenu *submenu = menu ? menu : [NSMenu new];
    [submenu setTitle:path]; // Used by selector
    
    NSInteger numOtherApps = 0;
    NSString *defaultApp = [self defaultHandlerApplicationForFile:path];
    if (defaultApp) {
        // Add menu item for default app
        NSString *defaultAppName = [NSString stringWithFormat:@"%@ (default)", [[NSFileManager defaultManager]
                                                                                displayNameAtPath:defaultApp]];
        NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile:defaultApp];
        [icon setSize:NSMakeSize(16,16)];
        
        NSMenuItem *defaultAppItem = [submenu addItemWithTitle:defaultAppName
                                                        action:sel
                                                 keyEquivalent:@""];
        [defaultAppItem setImage:icon];
        [defaultAppItem setTarget:targ];
        [defaultAppItem setToolTip:defaultApp];
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 270000 // Only in macOS 27 SDK and later
        if (@available(macOS 27.0, *)) {
            [defaultAppItem setPreferredImageVisibility:NSMenuItemImageVisibilityVisible];
        }
#endif
        
        [submenu addItem:[NSMenuItem separatorItem]];
        
        // Add items for all other apps that can open this file
        NSArray<NSString*> *apps = [self handlerApplicationsForFile:path];
        if ([apps count]) {
        
            apps = [apps sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        
            for (NSString *appPath in apps) {
                if ([appPath isEqualToString:defaultApp]) {
                    continue; // Skip previously listed default app
                }
                
                numOtherApps++;
                NSString *title = [[NSFileManager defaultManager] displayNameAtPath:appPath];
                
                NSMenuItem *item = [submenu addItemWithTitle:title
                                                      action:sel
                                               keyEquivalent:@""];
                [item setTarget:targ];
                [item setToolTip:appPath];
                
                NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile:appPath];
                if (icon) {
                    [icon setSize:NSMakeSize(16,16)];
                    [item setImage:icon];
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 270000 // Only in macOS 27 SDK and later
                    if (@available(macOS 27.0, *)) {
                        [item setPreferredImageVisibility:NSMenuItemImageVisibilityVisible];
                    }
#endif
                }
            }
            
        } else {
            [submenu addItem:noneMenuItem];
        }
    }
    
    if (numOtherApps) {
        [submenu addItem:[NSMenuItem separatorItem]];
    }
    
    NSMenuItem *selectItem = [submenu addItemWithTitle:@"Select..."
                                                action:sel
                                         keyEquivalent:@""];
    [selectItem setTarget:targ];
    
    return submenu;
}

// Handler for when user selects item in Open With menu
- (void)_openWith:(id)sender {
    NSString *appPath = [sender toolTip];
    NSURL *appURL = [NSURL fileURLWithPath:appPath];
    NSString *filePath = [[sender menu] title];
    NSURL *fileURL = [NSURL fileURLWithPath:filePath];
    
    if ([[sender title] isEqualToString:@"Select..."]) {
        // Create open panel
        NSOpenPanel *oPanel = [NSOpenPanel openPanel];
        [oPanel setAllowsMultipleSelection:NO];
        [oPanel setCanChooseDirectories:NO];
        [oPanel setAllowedContentTypes:@[UTTypeApplicationBundle]];
        
        // Set Applications folder as default directory
        NSArray<NSURL*> *applicationFolderURLs = [[NSFileManager defaultManager] URLsForDirectory:NSApplicationDirectory inDomains:NSLocalDomainMask];
        if ([applicationFolderURLs count]) {
            [oPanel setDirectoryURL:applicationFolderURLs[0]];
        }
        
        // Enter modal mode
        if ([oPanel runModal] == NSModalResponseOK) {
            appURL = [oPanel URLs][0];
        } else {
            return;
        }
    }
    
    if (appURL == nil) {
        appURL = [NSURL fileURLWithPath:appPath];
    }
    
    if (appURL == nil || fileURL == nil) {
        NSBeep();
        return;
    }
    
    
    [[NSWorkspace sharedWorkspace] openURLs:@[appURL]
                       withApplicationAtURL:appURL
                              configuration:[NSWorkspaceOpenConfiguration configuration]
                          completionHandler:nil];
}

#pragma mark - Info about file

- (NSString *)kindStringForFile:(NSString *)filePath {
    NSURL *url = [NSURL fileURLWithPath:filePath];
    NSString *type = nil;
    [url getResourceValue:&type
                   forKey:NSURLLocalizedTypeDescriptionKey
                    error:nil];
    if (type != nil) {
        return [type localizedCapitalizedString];
    }
    return @"Unknown";
}

- (NSString * _Nullable)UTIForFile:(NSString *)filePath {
    NSURL *url = [NSURL fileURLWithPath:filePath];
    MDItemRef item = MDItemCreateWithURL(NULL, (__bridge CFURLRef)url);
    if (!item) {
        return nil;
    }
    NSArray<NSString *> *names = @[(__bridge NSString *)kMDItemContentType];
    NSDictionary *dictionary = CFBridgingRelease(MDItemCopyAttributes(item, (__bridge CFArrayRef)names));
    CFRelease(item);
    
    return dictionary[@"kMDItemContentType"];
}

- (BOOL)canRevealFileAtPath:(NSString *)path {
    if (!path || ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        return NO;
    }
    NSError *err;
    NSDictionary<NSFileAttributeKey, id> *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:&err];
    if (!attrs || err) {
        return NO;
    }
    NSArray<NSFileAttributeType> *badTypes = \
    @[NSFileTypeSocket, NSFileTypeCharacterSpecial,
      NSFileTypeBlockSpecial, NSFileTypeUnknown];
    NSFileAttributeType type = [attrs objectForKey:NSFileType];
    return ![badTypes containsObject:type];
}

- (NSString *)fileSizeAsHumanReadableString:(UInt64)size {
    if (size < 1024ULL) {
        return [NSString stringWithFormat:@"%llu bytes", (UInt64)size];
    } else if (size < 1048576ULL) {
        return [NSString stringWithFormat:@"%llu KB", (UInt64)size / 1024];
    } else if (size < 1073741824ULL) {
        return [NSString stringWithFormat:@"%.1f MB", size / 1048576.0];
    }
    return [NSString stringWithFormat:@"%.1f GB", size / 1073741824.0];
}

#pragma mark - Finder actions

- (BOOL)showFinderGetInfoForFile:(NSString *)path {
    if (!path || [self canRevealFileAtPath:path] == NO) {
        return NO;
    }
    BOOL isDir;
    [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDir];
    NSString *type = isDir && ![self isFilePackageAtPath:path] ? @"folder" : @"file";
    
    NSString *escapedPath = [path stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
    escapedPath = [escapedPath stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    
    NSString *source = [NSString stringWithFormat:
@"set aFile to (POSIX file \"%@\") as text\n\
tell application \"Finder\"\n\
\tactivate\n\
\topen information window of %@ aFile\n\
end tell", escapedPath, type];
    
    return [self runAppleScript:source];
}

- (BOOL)moveFileToTrash:(NSString *)path {
    if ([self canRevealFileAtPath:path] == NO) {
        return NO;
    }
    NSURL *url = [NSURL fileURLWithPath:path];
    NSError *error;
    BOOL success = [[NSFileManager defaultManager] trashItemAtURL:url resultingItemURL:nil error:&error];
    if (!success) {
        NSLog(@"Failed to trash %@: %@", path, [error localizedDescription]);
    }
    return success;
}

- (BOOL)showPackageContents:(NSString *)path {
    if (!path) {
        return NO;
    }
    BOOL isDir;
    BOOL exists = [[NSFileManager defaultManager] fileExistsAtPath:path
                                                       isDirectory:&isDir];
    if (!exists || !isDir || ![self isFilePackageAtPath:path]) {
        return NO;
    }
    NSString *contentsPath = [path stringByAppendingString:@"/Contents"];
    return [self selectFile:contentsPath
   inFileViewerRootedAtPath:[contentsPath stringByDeletingLastPathComponent]];
}

#pragma mark - Util

- (BOOL)runAppleScript:(NSString *)scriptSource {
    NSAppleScript *appleScript = [[NSAppleScript alloc] initWithSource:scriptSource];
    if (appleScript) {
        NSDictionary *error;
        if ([appleScript executeAndReturnError:&error] == nil) {
            NSLog(@"AppleScript error: %@ (error %@)", error[NSAppleScriptErrorMessage], error[NSAppleScriptErrorNumber]);
            return NO;
        }
        return YES;
    }
    NSLog(@"AppleScript initialization failed.");
    return NO;
}

@end
