// What the Objective-C files share.
#pragma once
#import <Foundation/Foundation.h>

NSString *shrike_str(const uint8_t *text, size_t len);
// Writes as much of `text` as there is room for. Gives how long that is.
size_t shrike_give(NSString *text, uint8_t *out, size_t cap);
// The loop sleeps until something happens in the window. Any thread may wake it.
void shrike_wake_loop(void);
