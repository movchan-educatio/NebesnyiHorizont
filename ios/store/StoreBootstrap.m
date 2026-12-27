#import <Foundation/Foundation.h>

extern void sky_store_start(void);

// Start once on the app's main run loop, without modifying Godot template code.
__attribute__((constructor)) static void registerSkyStore(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        sky_store_start();
    });
}
