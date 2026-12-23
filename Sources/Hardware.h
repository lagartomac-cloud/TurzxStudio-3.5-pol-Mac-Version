#include <stdint.h>
typedef struct { double user,system,mem,swap,die,gpuTemp,gpu; } Stats;
Stats metrics(void);
int usbStart(int brightness);
int usbSend(const uint8_t *rgba,int brightness);
void usbStop(void);
void encode565(const uint8_t *rgba,uint8_t *pixels,int count);
int usbConnect(void);
const char *usbDetail(void);
int displayPresent(void);
