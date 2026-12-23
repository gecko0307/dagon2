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

module gscript.strutil;

import core.stdc.stdlib;
import core.stdc.string;

import gscript.arena;
import gscript.vec;

/**
 * String helpers that need no garbage collector and no Phobos: character classes, comparison and
 * search, a string builder (StrBuf), conversion of numbers to text and back, UTF-8.
 *
 * Strings here are slices (`string`, `const(char)[]`), not zero-terminated, except where cstr() says so.
 * Compare them with strEq(), not with ==.
 */

// Characters

bool charIsDigit(char c)
{
    return c >= '0' && c <= '9';
}

bool charIsUpper(char c)
{
    return c >= 'A' && c <= 'Z';
}

bool charIsLower(char c)
{
    return c >= 'a' && c <= 'z';
}

bool charIsAlpha(char c)
{
    return charIsUpper(c) || charIsLower(c);
}

bool charIsAlnum(char c)
{
    return charIsAlpha(c) || charIsDigit(c);
}

bool charIsHexDigit(char c)
{
    return charIsDigit(c) || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
}

bool charIsSpace(char c)
{
    return c == ' ' || (c >= 9 && c <= 13);
}

char charToLower(char c)
{
    return charIsUpper(c) ? cast(char)(c + 32) : c;
}

char charToUpper(char c)
{
    return charIsLower(c) ? cast(char)(c - 32) : c;
}

/// Value of a hexadecimal digit, or -1.
int charHexValue(char c)
{
    if (charIsDigit(c))
        return c - '0';
    if (c >= 'a' && c <= 'f')
        return c - 'a' + 10;
    if (c >= 'A' && c <= 'F')
        return c - 'A' + 10;
    return -1;
}

// Comparison and search

bool strEq(const(char)[] a, const(char)[] b)
{
    if (a.length != b.length)
        return false;
    if (a.length == 0)
        return true;
    return memcmp(a.ptr, b.ptr, a.length) == 0;
}

bool strStarts(const(char)[] s, const(char)[] prefix)
{
    if (prefix.length > s.length)
        return false;
    return strEq(s[0 .. prefix.length], prefix);
}

bool strEnds(const(char)[] s, const(char)[] suffix)
{
    if (suffix.length > s.length)
        return false;
    return strEq(s[$ - suffix.length .. $], suffix);
}

/// Index of the first c at or after `from`, or -1.
ptrdiff_t strFindChar(const(char)[] s, char c, size_t from = 0)
{
    for (size_t i = from; i < s.length; i++)
        if (s[i] == c)
            return cast(ptrdiff_t)i;
    return -1;
}

/// Index of the first occurrence of needle at or after `from`, or -1.
ptrdiff_t strFind(const(char)[] s, const(char)[] needle, size_t from = 0)
{
    if (needle.length == 0)
        return cast(ptrdiff_t)from;
    if (needle.length > s.length)
        return -1;
    size_t last = s.length - needle.length;
    for (size_t i = from; i <= last; i++)
        if (s[i] == needle[0] && strEq(s[i .. i + needle.length], needle))
            return cast(ptrdiff_t)i;
    return -1;
}

/// A slice without the white space at both ends (no copy).
string strTrim(string s)
{
    size_t a = 0;
    size_t b = s.length;
    while (a < b && charIsSpace(s[a]))
        a++;
    while (b > a && charIsSpace(s[b - 1]))
        b--;
    return s[a .. b];
}

// UTF-8

/// Writes the UTF-8 encoding of a code point to out (at most 4 bytes). Returns the number of bytes.
size_t utf8Encode(uint cp, char* out_)
{
    if (cp < 0x80)
    {
        out_[0] = cast(char)cp;
        return 1;
    }
    if (cp < 0x800)
    {
        out_[0] = cast(char)(0xC0 | (cp >> 6));
        out_[1] = cast(char)(0x80 | (cp & 0x3F));
        return 2;
    }
    if (cp < 0x10000)
    {
        out_[0] = cast(char)(0xE0 | (cp >> 12));
        out_[1] = cast(char)(0x80 | ((cp >> 6) & 0x3F));
        out_[2] = cast(char)(0x80 | (cp & 0x3F));
        return 3;
    }
    out_[0] = cast(char)(0xF0 | ((cp >> 18) & 0x07));
    out_[1] = cast(char)(0x80 | ((cp >> 12) & 0x3F));
    out_[2] = cast(char)(0x80 | ((cp >> 6) & 0x3F));
    out_[3] = cast(char)(0x80 | (cp & 0x3F));
    return 4;
}

/// True if the string is well-formed UTF-8.
bool utf8Valid(const(char)[] s)
{
    size_t i = 0;
    while (i < s.length)
    {
        ubyte c = cast(ubyte)s[i];
        size_t extra;
        uint cp;
        if (c < 0x80)
        {
            i++;
            continue;
        }
        else if ((c & 0xE0) == 0xC0)
        {
            extra = 1;
            cp = c & 0x1F;
        }
        else if ((c & 0xF0) == 0xE0)
        {
            extra = 2;
            cp = c & 0x0F;
        }
        else if ((c & 0xF8) == 0xF0)
        {
            extra = 3;
            cp = c & 0x07;
        }
        else
            return false;

        if (i + extra >= s.length)
            return false;
        for (size_t k = 1; k <= extra; k++)
        {
            ubyte cc = cast(ubyte)s[i + k];
            if ((cc & 0xC0) != 0x80)
                return false;
            cp = (cp << 6) | (cc & 0x3F);
        }
        if ((extra == 1 && cp < 0x80) ||
            (extra == 2 && cp < 0x800) ||
            (extra == 3 && cp < 0x10000) ||
            cp > 0x10FFFF ||
            (cp >= 0xD800 && cp <= 0xDFFF))
            return false;
        i += extra + 1;
    }
    return true;
}

// String builder

/**
 * Builds a string piece by piece. Set `buf.arena` to take the memory from an Arena (see Vec).
 * str() is valid until the next change; use Arena.store() to keep it.
 */
struct StrBuf
{
    Vec!char buf;

    void setArena(Arena* arena)
    {
        buf.arena = arena;
    }

    void put(const(char)[] s)
    {
        buf.appendAll(s);
    }

    void putc(char c)
    {
        buf.append(c);
    }

    void putRepeat(char c, size_t n)
    {
        for (size_t i = 0; i < n; i++)
            buf.append(c);
    }

    void putLong(long v)
    {
        if (v < 0)
        {
            buf.append('-');
            putUlong(cast(ulong)(-(v + 1)) + 1);
        }
        else
            putUlong(cast(ulong)v);
    }

    void putUlong(ulong v)
    {
        char[20] d;
        size_t k = 20;
        do
        {
            d[--k] = cast(char)('0' + v % 10);
            v /= 10;
        }
        while (v != 0);
        buf.appendAll(d[k .. 20]);
    }

    /// Like C's %g with the given number of significant digits (D's default output of a double uses 6).
    void putDouble(double v, int precision = 6)
    {
        formatDoubleG(&this, v, precision);
    }

    size_t length()
    {
        return buf.length;
    }

    void clear()
    {
        buf.length = 0;
    }

    /// The text so far (not zero-terminated).
    string str()
    {
        return cast(string)buf.slice();
    }

    /// The text so far followed by a zero byte (which is not counted in length).
    const(char)* cstr()
    {
        buf.reserve(buf.length + 1);
        buf.data[buf.length] = 0;
        return buf.data;
    }

    void free()
    {
        buf.free();
    }
}

// Numbers to text

private immutable double[23] pow10table = [
    1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11,
    1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22
];

/// x * 10^k
double scale10(double x, int k)
{
    while (k > 22)
    {
        x *= 1e22;
        k -= 22;
    }
    while (k < -22)
    {
        x /= 1e22;
        k += 22;
    }
    if (k >= 0)
        return x * pow10table[k];
    return x / pow10table[-k];
}

/// Formats like C's %g: `precision` significant digits (1..17), no trailing zeros, exponent form for very big or small numbers. "nan", "inf" and "-inf" for the special values.
void formatDoubleG(StrBuf* b, double x, int precision)
{
    if (precision < 1)
        precision = 1;
    if (precision > 17)
        precision = 17;

    if (x != x)
    {
        b.put("nan");
        return;
    }

    ulong bits = *cast(ulong*)&x;
    if ((bits >> 63) != 0)
    {
        b.putc('-');
        x = -x;
    }
    if (x > 1.7976931348623157e308)
    {
        b.put("inf");
        return;
    }
    if (x == 0.0)
    {
        b.putc('0');
        return;
    }

    // Decimal exponent: estimate from the binary one, then correct
    int e2 = cast(int)((bits >> 52) & 0x7FF) - 1023;
    int e10 = cast(int)(e2 * 0.30102999566398120);
    double m = scale10(x, -e10);
    while (m >= 10.0)
    {
        m /= 10.0;
        e10++;
    }
    while (m < 1.0)
    {
        m *= 10.0;
        e10--;
    }

    // The digits as an integer of `precision` digits
    ulong unit = 1;
    for (int i = 1; i < precision; i++)
        unit *= 10;
    ulong d = cast(ulong)(m * cast(double)unit + 0.5);
    if (d >= unit * 10)
    {
        d /= 10;
        e10++;
    }

    char[20] ds;
    for (int i = precision - 1; i >= 0; i--)
    {
        ds[i] = cast(char)('0' + d % 10);
        d /= 10;
    }
    int nd = precision;
    while (nd > 1 && ds[nd - 1] == '0')
        nd--;

    if (e10 < -4 || e10 >= precision)
    {
        b.putc(ds[0]);
        if (nd > 1)
        {
            b.putc('.');
            b.put(ds[1 .. nd]);
        }
        b.putc('e');
        int ae = e10;
        if (ae < 0)
        {
            b.putc('-');
            ae = -ae;
        }
        else
            b.putc('+');
        if (ae < 10)
            b.putc('0');
        b.putLong(ae);
    }
    else if (e10 >= 0)
    {
        for (int i = 0; i <= e10; i++)
            b.putc(i < nd ? ds[i] : '0');
        if (nd > e10 + 1)
        {
            b.putc('.');
            b.put(ds[e10 + 1 .. nd]);
        }
    }
    else
    {
        b.put("0.");
        for (int i = 0; i < -e10 - 1; i++)
            b.putc('0');
        b.put(ds[0 .. nd]);
    }
}

// Text to numbers

/// Parses an unsigned integer in the given base (2..16). The whole string must be digits.
bool parseUlong(const(char)[] s, uint base, ulong* result)
{
    if (s.length == 0)
        return false;
    ulong v = 0;
    for (size_t i = 0; i < s.length; i++)
    {
        int dv = charHexValue(s[i]);
        if (dv < 0 || cast(uint)dv >= base)
            return false;
        v = v * base + cast(uint)dv;
    }
    *result = v;
    return true;
}

/**
 * Parses a number: optional sign, then decimal digits with an optional fraction and exponent
 * ("12", "3.14", "1e-5", "2.5E3"), or 0x followed by hexadecimal digits, or inf / nan. A trailing
 * "f" is accepted, spaces at the ends are ignored. Returns false if it is not a number.
 */
bool parseDouble(const(char)[] s, double* result)
{
    size_t i = 0;
    size_t n = s.length;
    while (i < n && charIsSpace(s[i]))
        i++;
    while (n > i && charIsSpace(s[n - 1]))
        n--;
    if (i >= n)
        return false;

    bool neg = false;
    if (s[i] == '+' || s[i] == '-')
    {
        neg = s[i] == '-';
        i++;
    }
    if (i >= n)
        return false;

    const(char)[] rest = s[i .. n];
    if (strEq(rest, "inf") || strEq(rest, "infinity"))
    {
        *result = neg ? -double.infinity : double.infinity;
        return true;
    }
    if (strEq(rest, "nan"))
    {
        *result = double.nan;
        return true;
    }

    if (rest.length > 2 && rest[0] == '0' && (rest[1] == 'x' || rest[1] == 'X'))
    {
        ulong hv;
        if (!parseUlong(rest[2 .. $], 16, &hv))
            return false;
        double dv = cast(double)hv;
        *result = neg ? -dv : dv;
        return true;
    }

    ulong mant = 0;
    int digitsUsed = 0;
    int exp10 = 0;
    bool any = false;

    while (i < n && charIsDigit(s[i]))
    {
        int dg = s[i] - '0';
        any = true;
        if (mant == 0 && dg == 0)
        {
        }
        else if (digitsUsed < 19)
        {
            mant = mant * 10 + dg;
            digitsUsed++;
        }
        else
            exp10++;
        i++;
    }

    if (i < n && s[i] == '.')
    {
        i++;
        while (i < n && charIsDigit(s[i]))
        {
            int dg = s[i] - '0';
            any = true;
            if (mant == 0 && dg == 0)
                exp10--;
            else if (digitsUsed < 19)
            {
                mant = mant * 10 + dg;
                digitsUsed++;
                exp10--;
            }
            i++;
        }
    }

    if (!any)
        return false;

    if (i < n && (s[i] == 'e' || s[i] == 'E'))
    {
        i++;
        bool eneg = false;
        if (i < n && (s[i] == '+' || s[i] == '-'))
        {
            eneg = s[i] == '-';
            i++;
        }
        if (i >= n || !charIsDigit(s[i]))
            return false;
        int ev = 0;
        while (i < n && charIsDigit(s[i]))
        {
            if (ev < 10000)
                ev = ev * 10 + (s[i] - '0');
            i++;
        }
        exp10 += eneg ? -ev : ev;
    }

    if (i < n && (s[i] == 'f' || s[i] == 'F'))
        i++;
    if (i != n)
        return false;

    double v = scale10(cast(double)mant, exp10);
    *result = neg ? -v : v;
    return true;
}
