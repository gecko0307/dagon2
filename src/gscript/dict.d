/*
This is free and unencumbered software released into the public domain.

Anyone is free to copy, modify, publish, use, compile, sell, or
distribute this software, either in source code form or as a compiled
binary, for any purpose, commercial or non-commercial, and by any means.

In jurisdictions that recognize copyright laws, the author or authors
of this software dedicate any and all copyright interest in the software
to the public domain. We make this dedication for the benefit of the
public at large and to the detriment of our heirs and successors.
We intend this dedication to be an overt act of relinquishment in 
perpetuity of all present and future rights to this software under
copyright law.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.

For more information, please refer to <https://unlicense.org>
*/

module gscript.dict;

import core.stdc.stdlib;
import core.stdc.string;

import gscript.arena;
import gscript.strutil;

/**
 * A hash table with string keys and no garbage collector (open addressing).
 *
 * The keys are not copied: a key is a slice that must stay valid as long as the table is used
 * (string literals, or strings in an Arena that outlives the table). The memory comes from the
 * heap, or from an Arena if `arena` is set before the first insertion.
 *
 * A zero-initialized StrDict is empty and ready to use. It is a plain value: do not use copies of it.
 *
 *     StrDict!int d;
 *     d.set("one", 1);
 *     int* p = d.find("one");      // null if there is no such key
 *     d.free();
 */
struct StrDictEntry(V)
{
    string key;
    V value;
    bool used;
}

struct StrDict(V)
{
    StrDictEntry!V* table;
    size_t capacity;   // a power of two, or 0
    size_t count;
    Arena* arena;

    private static size_t hashOf(string s)
    {
        ulong h = 1469598103934665603UL;
        for (size_t i = 0; i < s.length; i++)
        {
            h ^= cast(ubyte)s[i];
            h *= 1099511628211UL;
        }
        return cast(size_t)h;
    }

    private void grow()
    {
        size_t newCap = capacity == 0 ? 8 : capacity * 2;
        size_t bytes = newCap * StrDictEntry!V.sizeof;
        StrDictEntry!V* nt;
        if (arena !is null)
            nt = cast(StrDictEntry!V*)arena.allocate(bytes, StrDictEntry!V.alignof);
        else
        {
            nt = cast(StrDictEntry!V*)malloc(bytes);
            if (nt is null)
                outOfMemory();
        }
        for (size_t i = 0; i < newCap; i++)
            nt[i].used = false;

        // Move the entries into the new table
        size_t mask = newCap - 1;
        for (size_t i = 0; i < capacity; i++)
        {
            if (!table[i].used)
                continue;
            size_t at = hashOf(table[i].key) & mask;
            while (nt[at].used)
                at = (at + 1) & mask;
            nt[at] = table[i];
        }

        if (arena is null && table !is null)
            .free(table);
        table = nt;
        capacity = newCap;
    }

    /// A pointer to the value of the key, or null if it is not there.
    V* find(string key)
    {
        if (capacity == 0)
            return null;
        size_t mask = capacity - 1;
        size_t at = hashOf(key) & mask;
        while (table[at].used)
        {
            if (strEq(table[at].key, key))
                return &table[at].value;
            at = (at + 1) & mask;
        }
        return null;
    }

    bool contains(string key)
    {
        return find(key) !is null;
    }

    /// A pointer to the value of the key; the key is added (with V.init) if it is not there.
    V* insert(string key)
    {
        V* existing = find(key);
        if (existing !is null)
            return existing;
        if ((count + 1) * 2 > capacity)
            grow();
        size_t mask = capacity - 1;
        size_t at = hashOf(key) & mask;
        while (table[at].used)
            at = (at + 1) & mask;
        table[at].key = key;
        table[at].value = V.init;
        table[at].used = true;
        count++;
        return &table[at].value;
    }

    /// Sets the value of the key.
    void set(string key, V value)
    {
        V* p = insert(key);
        *p = value;
    }

    /// Gives the memory back (to the heap; for an arena, only forgets it).
    void free()
    {
        if (arena is null && table !is null)
            .free(table);
        table = null;
        capacity = 0;
        count = 0;
    }
}
