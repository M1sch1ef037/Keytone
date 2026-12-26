#include <stdint.h>
#include <AudioToolbox/AudioToolbox.h>
int storeClip(int id, const float *pcm, int samples);
void triggerClip(int id, float gain, float pan, float speed);
void renderClips(AudioBufferList *output, uint32_t frames);
