/*
** $Id: ltable.h,v 1.43 2002/11/07 16:03:33 roberto Exp roberto $
** Lua tables (hash)
** See Copyright Notice in lua.h
*/

#ifndef ltable_h
#define ltable_h

#include "lobject.h"


#define gnode(t,i)	(&(t)->node[i])
#define gkey(n)		(&(n)->i_key)
#define gval(n)		(&(n)->i_val)


/*
** moho64: luaH_getstr in place, for the VM
*/
static inline const TObject *luaH_getstri (const Table *t, const TString *key) {
  const Node *n = gnode(t, lmod(key->tsv.hash, sizenode(t)));
  for (;;) {  /* check whether `key' is somewhere in the chain */
    if (n->i_key.value.gc == cast(const GCObject *, key) && ttisstring(gkey(n)))
      return gval(n);  /* that's it */
    if (gnext(n) == 0) return &luaO_nilobject;
    n += gnext(n);
  }
}

/* moho64: Table::cobj is set (lobject.h) */
void luaH_notecobj (Table *t, Udata *u);

/* moho64: t gets TF_INST (lobject.h) */
void luaH_markinst (Table *t);

const TObject *luaH_getnum (Table *t, int key);
TObject *luaH_setnum (lua_State *L, Table *t, int key);
const TObject *luaH_getstr (Table *t, TString *key);
const TObject *luaH_get (Table *t, const TObject *key);
TObject *luaH_set (lua_State *L, Table *t, const TObject *key);
Table *luaH_new (lua_State *L, int narray, int lnhash);
/* moho64: a new table gets at once the array part that storing t[1] .. t[n] in that order would grow (ltable.c) */
void luaH_gpg_arrayfor (lua_State *L, Table *t, int n);
void luaH_free (lua_State *L, Table *t);
int luaH_next (lua_State *L, Table *t, StkId key);
/* moho64: luaH_next that answers -1 for a key it would raise on (the generic for's own step, lvm.c) */
int luaH_nexttry (lua_State *L, Table *t, StkId key);
/* moho64: MOHO64_DEBUG_OBJWALKS, a walk over t begins (lwalklog.c) */
void luaH_notewalk (lua_State *L, Table *t);

/* exported only for debugging */
Node *luaH_mainposition (const Table *t, const TObject *key);


#endif
