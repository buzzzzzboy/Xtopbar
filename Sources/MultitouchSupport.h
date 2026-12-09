// 私有 MultitouchSupport.framework 的 C 型別定義（移植自 Lunchnpai）。
// 函式在執行期用 dlopen / dlsym 取得（見 MultitouchBridge.swift），這份標頭只負責
// 釘死 MTTouch 的記憶體佈局與 callback 簽名 —— 用 C 標頭而不是 Swift struct，
// 是讓佈局由 C 規則保證。build.sh 以 -import-objc-header 帶進來。
#ifndef XTOPBAR_MULTITOUCH_SUPPORT_H
#define XTOPBAR_MULTITOUCH_SUPPORT_H

#include <CoreFoundation/CoreFoundation.h>

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position, velocity; } MTVector;

typedef struct {
    int32_t  frame;
    double   timestamp;
    int32_t  identifier;
    int32_t  state;        // 4 = touching (see MTTouchState)
    int32_t  fingerID;
    int32_t  handID;
    MTVector normalized;   // position in 0...1 trackpad coordinates
    float    size;
    int32_t  zero1;
    float    angle;
    float    majorAxis;
    float    minorAxis;
    MTVector absolute;     // millimetres
    int32_t  zero2;
    int32_t  zero3;
    float    density;
} MTTouch;

enum MTTouchState {
    MTTouchStateNotTracking = 0,
    MTTouchStateStartInRange = 1,
    MTTouchStateHoverInRange = 2,
    MTTouchStateMakeTouch = 3,
    MTTouchStateTouching = 4,
    MTTouchStateBreakTouch = 5,
    MTTouchStateLingerInRange = 6,
    MTTouchStateOutOfRange = 7
};

typedef void *MTDeviceRef;

typedef int (*MTContactCallbackFunction)(MTDeviceRef device, MTTouch *touches, int32_t count,
                                         double timestamp, int32_t frame);

typedef CFMutableArrayRef (*MTDeviceCreateListFn)(void);
typedef void (*MTRegisterContactFrameCallbackFn)(MTDeviceRef, MTContactCallbackFunction);
typedef void (*MTUnregisterContactFrameCallbackFn)(MTDeviceRef, MTContactCallbackFunction);
typedef int  (*MTDeviceStartFn)(MTDeviceRef, int32_t);
typedef int  (*MTDeviceStopFn)(MTDeviceRef);
typedef void (*MTDeviceReleaseFn)(MTDeviceRef);

#endif
