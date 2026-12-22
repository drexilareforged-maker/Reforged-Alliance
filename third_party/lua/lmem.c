/*
** $Id: lmem.c,v 1.60 2002/11/21 14:14:42 roberto Exp roberto $
** Interface to Memory Manager
** See Copyright Notice in lua.h
*/


#include <stdlib.h>
#include <string.h>

#define lmem_c

#include "lua.h"

#include "ldebug.h"
#include "ldo.h"
#include "lmem.h"
#include "lobject.h"
#include "lstate.h"



/*
** definition for realloc function. It must assure that l_realloc(NULL,
** 0, x) allocates a new block (ANSI C assures that). (`os' is the old
** block size; some allocators may use that.)
*/
#ifdef MOHO64_MIMALLOC
#include <mimalloc.h>
/* replayseek2: the simulation's own block (src/core/sim_heap.h). Weak: a program without it takes mimalloc as before. */
extern int moho_simheap_tl_on(void) __attribute__((weak));
extern int moho_simheap_contains(const void *p) __attribute__((weak));
extern void *moho_simheap_realloc(void *p, size_t n) __attribute__((weak));
extern void moho_simheap_free(void *p) __attribute__((weak));
int luaM_simheap_now (void) {
  return moho_simheap_tl_on && moho_simheap_tl_on();
}
static void *l_realloc_sim (lua_State *L, void *b, size_t s) {
  if (moho_simheap_contains) {
    int sim = (b != NULL) ? moho_simheap_contains(b) : (L ? G(L)->simheap : moho_simheap_tl_on());
    if (sim) {
      void *r = moho_simheap_realloc(b, s);
      if (r) return r;
      /* the block is full: memory from elsewhere, and the copy is lost for good (the caller sees it as tainted) */
      if (b == NULL) return mi_realloc(NULL, s);
      return NULL;
    }
  }
  return mi_realloc(b, s);
}
static void l_free_sim (void *b) {
  if (moho_simheap_contains && moho_simheap_contains(b)) moho_simheap_free(b);
  else mi_free(b);
}
/* the incremental collector's own buffers (lgcinc.c): in the block for a state that lives there, else the C library's */
void *luaM_gcrealloc (int sim, void *p, size_t n) {
  if (moho_simheap_contains && (p ? moho_simheap_contains(p) : sim)) {
    void *r = moho_simheap_realloc(p, n);
    if (r || p) return r;
    return realloc(NULL, n);  /* (the block is full: memory from elsewhere) */
  }
  return realloc(p, n);
}
void *luaM_gccalloc (int sim, size_t n, size_t sz) {
  void *p = luaM_gcrealloc(sim, NULL, n * sz);
  if (p) memset(p, 0, n * sz);
  return p;
}
void luaM_gcfree (void *p) {
  if (p == NULL) return;
  if (moho_simheap_contains && moho_simheap_contains(p)) moho_simheap_free(p);
  else free(p);
}
#define l_realloc(L,b,os,s)	l_realloc_sim(L,b,s)
#define l_free(L,b,os)	l_free_sim(b)
#endif

#ifndef l_realloc
#define l_realloc(L,b,os,s)	realloc(b,s)
int luaM_simheap_now (void) { return 0; }
/* (the incremental collector's own buffers, lgcinc.c: the C library's) */
void *luaM_gcrealloc (int sim, void *p, size_t n) { (void)sim; return realloc(p, n); }
void *luaM_gccalloc (int sim, size_t n, size_t sz) { (void)sim; return calloc(n, sz); }
void luaM_gcfree (void *p) { free(p); }
#endif

/*
** definition for free function. (`os' is the old block size; some
** allocators may use that.)
*/
#ifndef l_free
#define l_free(L,b,os)	free(b)
#endif


#define MINSIZEARRAY	4


void *luaM_growaux (lua_State *L, void *block, int *size, int size_elems,
                    int limit, const char *errormsg) {
  void *newblock;
  int newsize = (*size)*2;
  if (newsize < MINSIZEARRAY)
    newsize = MINSIZEARRAY;  /* minimum size */
  else if (*size >= limit/2) {  /* cannot double it? */
    if (*size < limit - MINSIZEARRAY)  /* try something smaller... */
      newsize = limit;  /* still have at least MINSIZEARRAY free places */
    else luaG_runerror(L, errormsg);
  }
  newblock = luaM_realloc(L, block,
                          cast(lu_mem, *size)*cast(lu_mem, size_elems),
                          cast(lu_mem, newsize)*cast(lu_mem, size_elems));
  *size = newsize;  /* update only when everything else is OK */
  return newblock;
}


/*
** generic allocation routine.
*/
void *luaM_realloc (lua_State *L, void *block, lu_mem oldsize, lu_mem size) {
  lua_assert((oldsize == 0) == (block == NULL));
  if (size == 0) {
    if (block != NULL) {
      l_free(L, block, oldsize);
      block = NULL;
    }
    else return NULL;  /* avoid `nblocks' computations when oldsize==size==0 */
  }
  else if (size >= MAX_SIZET)
    luaG_runerror(L, "memory allocation error: block too big");
  else {
    block = l_realloc(L, block, oldsize, size);
    if (block == NULL) {
      if (L)
        luaD_throw(L, LUA_ERRMEM);
      else return NULL;  /* error before creating state! */
    }
  }
  if (L) {
    lua_assert(G(L) != NULL && G(L)->nblocks > 0);
    G(L)->nblocks -= oldsize;
    G(L)->nblocks += size;
  }
  return block;
}

