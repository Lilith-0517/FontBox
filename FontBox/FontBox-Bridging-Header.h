//
//  FontBox-Bridging-Header.h
//  FontBox
//
//  Minimal C surface of the vendored lara-f2 core that FontBox's Swift
//  backend uses. Everything else stays behind the C implementation.
//

@import UIKit;
#import <Foundation/Foundation.h>

#import "krw_bridge.h"
#import "offsets_profile.h"
#import "pe/vfs.h"
#import "pe/sbx.h"
