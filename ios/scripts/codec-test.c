#include <opencore-amrnb/interf_enc.h>
#include <opencore-amrnb/interf_dec.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
int main(void) {
 void *encoder=Encoder_Interface_init(0),*decoder=Decoder_Interface_init();assert(encoder&&decoder);
 short samples[160],decoded[160];unsigned char frame[64];long energy=0;
 for(int round=0;round<10;round++){
  for(int i=0;i<160;i++)samples[i]=(short)(sin((round*160+i)*2*3.14159265359*440/8000)*9000);
  int size=Encoder_Interface_Encode(encoder,MR795,samples,frame,0);
  assert(size==21);assert(((frame[0]>>3)&15)==5);assert((frame[0]&0x83)==0);
  Decoder_Interface_Decode(decoder,frame,decoded,0);
  for(int i=0;i<160;i++)energy+=labs(decoded[i]);
 }
 assert(energy>10000);Encoder_Interface_exit(encoder);Decoder_Interface_exit(decoder);puts("AMR-NB MR795 encode/decode: audio real y trama Android correctos");return 0;
}
