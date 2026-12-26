#include "Mixer.h"
#include <math.h>
#include <stdatomic.h>
#include <string.h>

// The main thread loads the bank once and publishes small play commands.
// The audio callback never allocates, locks or calls the file system.
enum { count = 128, capacity = 8192, channels = 32 };
static float bank[count][capacity];
static int sizes[count];
typedef struct { int clip; float pos, step, left, right; } Voice;
static Voice queue[count], playing[channels];
static atomic_uint readHead, writeHead;
static unsigned cursor;
int storeClip(int id, const float *pcm, int samples) {
    if (id < 0 || id >= count || samples < 2 || samples >= capacity) return 0;
    memcpy(bank[id], pcm, samples * sizeof(float));
    sizes[id] = samples;
    return 1;
}
void triggerClip(int id, float gain, float pan, float speed) {
    if (id < 0 || id >= count || sizes[id] == 0 || gain <= 0) return;
    unsigned w = atomic_load(&writeHead);
    if(w - atomic_load(&readHead) >= count) return;
    float angle = (pan + 1.f) * M_PI_4;
    queue[w % count] = (Voice){id,0,speed * .5f,gain*cosf(angle),gain*sinf(angle)};
    atomic_store(&writeHead,w+1);
}
void renderClips(AudioBufferList *output, uint32_t frames) {
    if (output->mNumberBuffers != 2) return;
    float *l = output->mBuffers[0].mData, *r = output->mBuffers[1].mData;
    memset(l,0,frames*sizeof(float)); memset(r,0,frames*sizeof(float));
    unsigned rd = atomic_load(&readHead), w = atomic_load(&writeHead);
    while(rd != w) playing[cursor++ % channels] = queue[rd++ % count];
    atomic_store(&readHead,rd);
    int active = 0;
    for(int i=0;i<channels;i++) {
        Voice *v=&playing[i];
        if(v->step == 0) continue;
        active++;
        float *p=bank[v->clip];
        int n=sizes[v->clip];
        for(unsigned j=0;j<frames;j++) {
            int k=(int)v->pos;
            if(k>=n) { v->step=0; break; }
            float x=p[k]+(v->pos-k)*(p[k+1]-p[k]);
            l[j]+=x*v->left; r[j]+=x*v->right;
            v->pos+=v->step;
        }
    }
    if(active>1) for(unsigned j=0;j<frames;j++) {
        l[j]=fminf(1,fmaxf(-1,l[j])); r[j]=fminf(1,fmaxf(-1,r[j]));
    }
}
