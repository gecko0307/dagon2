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

module gscript.vec;

import core.stdc.stdlib;
import core.stdc.string;

import gscript.arena;

/**
 * A growable array without a garbage collector.
 *
 * The memory comes from the heap (umalloc), or from an Arena if `arena` is set before the first
 * element is added; in that case it is never freed one by one (the arena takes it all back, and
 * the old memory of a Vec that grew stays in the arena until then).
 *
 * A zero-initialized Vec is empty and ready to use. It is a plain value: copying it copies the
 * pointer, so do not use both copies. Running out of memory ends the program (see outOfMemory()).
 *
 *     Vec!int v;
 *     v.append(10);
 *     foreach (x; v.slice()) { ... }
 *     v.free();
 */
struct Vec(T)
{
    T* data;
    size_t length;
    size_t capacity;
    Arena* arena;

    /// Makes room for at least n elements.
    void reserve(size_t n)
    {
        if (n <= capacity)
            return;
        size_t newCap = capacity == 0 ? 8 : capacity;
        while (newCap < n)
            newCap *= 2;
        size_t bytes = newCap * T.sizeof;
        T* p;
        if (arena !is null)
        {
            p = cast(T*)arena.allocate(bytes, T.alignof);
            if (length > 0)
                memcpy(p, data, length * T.sizeof);
        }
        else
        {
            p = cast(T*)realloc(data, bytes);
            if (p is null)
                outOfMemory();
        }
        data = p;
        capacity = newCap;
    }

    /// Adds an element at the end.
    void append(T value)
    {
        if (length == capacity)
            reserve(length + 1);
        data[length] = value;
        length++;
    }

    /// Adds all the elements of a slice at the end.
    void appendAll(const(T)[] values)
    {
        if (values.length == 0)
            return;
        reserve(length + values.length);
        memcpy(data + length, values.ptr, values.length * T.sizeof);
        length += values.length;
    }

    /// Inserts an element before the one at index (index == length adds it at the end).
    void insert(size_t index, T value)
    {
        if (index >= length)
        {
            append(value);
            return;
        }
        reserve(length + 1);
        memmove(data + index + 1, data + index, (length - index) * T.sizeof);
        data[index] = value;
        length++;
    }

    /// Removes the element at index, moving the following ones down.
    void removeAt(size_t index)
    {
        if (index >= length)
            return;
        if (index + 1 < length)
            memmove(data + index, data + index + 1, (length - index - 1) * T.sizeof);
        length--;
    }

    /// Removes the last element.
    void removeBack()
    {
        if (length > 0)
            length--;
    }

    /// Makes it empty, keeping the memory.
    void clear()
    {
        length = 0;
    }

    /// Gives the memory back (to the heap; for an arena, only forgets it).
    void free()
    {
        if (arena is null && data !is null)
            .free(data);
        data = null;
        length = 0;
        capacity = 0;
    }

    /// The elements as a slice. It is valid until the Vec grows or is freed.
    T[] slice()
    {
        return data[0 .. length];
    }

    ref T opIndex(size_t i)
    {
        return data[i];
    }

    T[] opSlice(size_t from, size_t to)
    {
        return data[from .. to];
    }

    size_t opDollar()
    {
        return length;
    }
}
