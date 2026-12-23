#define USB_MOCK 1
#include "../Sources/Hardware.c"
#include <assert.h>
#include <string.h>
#include <stdio.h>
static int mode,step,opened;
int libusb_init(Context **p){*p=(Context*)&step;return 0;}
void libusb_exit(Context *c){assert(c);}
USBHandle *libusb_open_device_with_vid_pid(Context *c,uint16_t v,uint16_t p){
 assert(c && v==0x1a86 && p==0x5722);
 if(mode==1)return NULL;
 opened++;step=0;return (USBHandle*)&opened;
}
int libusb_get_configuration(USBHandle *h,int *c){*c=0;return 0;}
int libusb_set_configuration(USBHandle *h,int c){assert(c==1);return 0;}
int libusb_claim_interface(USBHandle *h,int i){assert(h && i==1);return mode==2?-6:0;}
int libusb_release_interface(USBHandle *h,int i){assert(h && i==1);return 0;}
void libusb_close(USBHandle *h){assert(h && opened==1);opened--;}
int libusb_bulk_transfer(USBHandle *h,unsigned char ep,unsigned char *p,int n,int *done,unsigned int t){
 assert(h && ep==3 && t==1500);
 static const unsigned char expected[][11]={{0,0,0,0,0,109},{44,128,0,0,0,110},{0,0,0,0,0,121,100,1,64,1,224},{0,0,4,253,223,197}};
 if(step<4){assert(n==(step==2?11:6));assert(!memcmp(p,expected[step],n));}
 else{assert(n==512);if(mode==4)return -7;}
 step++;*done=n-(mode==3);return 0;
}
int main(void){
 static unsigned char pixel[320*480*4];
 mode=1;assert(usbStart(30)==-4);
 mode=2;assert(usbStart(30)==-6);
 mode=3;assert(usbStart(30)==-100);
 mode=4;assert(!usbStart(30));assert(usbSend(pixel,30)==-7);usbStop();
 mode=0;assert(!usbStart(30));assert(!usbSend(pixel,30));assert(step==604);
 usbStop();assert(!opened);puts("USB simulation passed");
}
