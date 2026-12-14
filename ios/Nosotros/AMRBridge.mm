#include "AMRBridge.h"
#include <opencore-amrnb/interf_enc.h>
#include <opencore-amrnb/interf_dec.h>
void *nos_amr_encoder_create(void) { return Encoder_Interface_init(0); }
void nos_amr_encoder_destroy(void *encoder) { if (encoder) Encoder_Interface_exit(encoder); }
int nos_amr_encode(void *encoder, const int16_t *samples, uint8_t *output) { return Encoder_Interface_Encode(encoder, MR795, samples, output, 0); }
void *nos_amr_decoder_create(void) { return Decoder_Interface_init(); }
void nos_amr_decoder_destroy(void *decoder) { if (decoder) Decoder_Interface_exit(decoder); }
void nos_amr_decode(void *decoder, const uint8_t *frame, int16_t *output) { Decoder_Interface_Decode(decoder, frame, output, 0); }
