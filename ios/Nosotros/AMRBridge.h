#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
void *nos_amr_encoder_create(void);
void nos_amr_encoder_destroy(void *encoder);
int nos_amr_encode(void *encoder, const int16_t *samples, uint8_t *output);
void *nos_amr_decoder_create(void);
void nos_amr_decoder_destroy(void *decoder);
void nos_amr_decode(void *decoder, const uint8_t *frame, int16_t *output);
#ifdef __cplusplus
}
#endif
