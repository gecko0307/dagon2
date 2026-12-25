# GScript

GScript (Green Script) is a concurrent dynamically-typed scripting language for D aimed at easy embedding and extending. Dagon 2 includes GScript3 virtual machine as part of the `BaseGame` class.

## Why GScript?

Most popular scripting engines are too cumbersome for embedding in languages other than C/C++. They also come with lots of architectural quirks, heavy runtimes and verbose APIs. GScript3 is designed to be:

- **Simple** - easy to embed into any D application with minimal effort;
- **Lightweight** - a minimalistic, GC-free virtual machine;
- **Concurrent** - built-in green threads/coroutines;
- **Extensible** - enables host applications to expose their functions and define runtime objects;
- **Familiar** - concise, JavaScript-like syntax.

## Features

GScript3 is a curly-bracket language heavily influenced by JavaScript, but it provides many unique features typically not found in popular scripting languages.

- Supports all standard features like functions, variables, external symbols and calls.
- The language is dynamically-typed. Variables can hold values of any type. Supported types are null, number, string, array, object, function, error and vector.
- The language is object-oriented and relies on prototype-based inheritance. Objects are created from other objects (prototypes), and property lookup follows the prototype chain: it first checks the object itself; if not found, it falls back to the prototype. Objects can have methods (function properties) that always implicitly receive a reference to object itself as a first argument when called.
- GScript3 is concurrent and implements a hybrid cooperative/preemptive multitasking. Threads are lightweight "green threads" managed by a scheduler built into the VM. Each thread is also a coroutine and may return a value (yield) multiple times. There are thread synchronization primitives (`await`, `sync`, Go-like channels).
- Isolated arenas. By default threads allocate their dynamic data in isolated local heaps. Thread-local reference types (objects, arrays, dynamically constructed strings) are not allowed to escape outside the thread's context. Using `shared` keyword you can explicitly create data in the global heap to safely escape references. Escape checker disallows passing thread-local data to external functions, but this can be unsafely bypassed using `escape` keyword.
- Error handling is done via an exception-like mechanism. Any thread can be terminated using `raise` keyword, yielding an arbitrary value, which is usually an error value, but can be anything; the semantics of raising is application-specific.
- AST macros. Macro is a symbolic name for an abstract expression. It is inserted (expanded) to the AST at the point where it is referenced. This feature allows to define compile-time constants and parametrized expressions.

## Examples

"Hello, world":

```
print "Hello, World!";
```

Arrays:

```
let arr = [2, 10, "hello"];
print arr.remove(1);
print arr.removeBack();
print arr.insert(2, 999);
print arr.slice(0, 2);
```

Objects and prototypes:

```
let Obj = {
    prop: "foo",
    test: func(self)
    {
        print self.prop;
    }
};

let ob = new Obj;

Obj.prop = 10;   // property is changed in the prototype
ob.test();       // prints 10 (inherited from prototype)

ob.prop = 5;
ob.test();       // prints 5 (ob now overrides prototype property)
```

Vectors:

```
const v = vector(3, 2, 1) + vector(1, 2, 3);
print v;
print normalize(v);
```

File I/O:

```
macro io = global.io;
macro time = global.time;

const filename = "dub.json";
if io.fileExists(filename)
{
    const input = io.readFile(filename);
    
    const t = time.datetime(io.fileModificationTime(filename));
    
    io.writeln("Year: ", t.year);
    io.writeln("Month: ", t.month);
    io.writeln("Day: ", t.day);
    io.writeln("Time: ", t.hour, ":", t.minute, ":", t.second);
}
```

Threads:

```
const obj = {
    test: func(self, init)
    {
        self.i = init;
        
        self.i += 1;
        yield self.i;
        
        self.i += 2;
        yield self.i;
        
        self.i += 3;
        return self.i;
    }
};

const thread = spawn(obj, 5) obj.test;

while(thread.running)
{
    print sync thread; // sync takes yielded value and pauses the thread
    thread.foo = "test";
    thread.resume();
}

print thread.foo; // "test"
thread.release();

print global.numThreads;
print global.numActiveThreads;
```

## Basic Usage in Dagon

```d
GScript script = game.gscript.compile("scripts/test.gs");
game.gscript.run(script);
script.free(); // When it is not needed anymore
```

## Script Methods

The idiomatic and recommended way to integrate script-based logic into a game is through inversion of control, by calling object methods registered in scripts. For example, the following code in GScript subscribes to key-press events:

```
world.onKeyDown = func(key)
{
    logInfo(key);
};
```

`world` object should be created on application side before running the script:

```d
GsObject* worldObj = game.gscript.createGlobalObject("world");
```

To trigger such events, use `call` method:

```d
override void onKeyDown(int key)
{
    game.gscript.call(worldObj, "onKeyDown", gsNumber(key));
}
```

## Exposing D Functions to Scripts

Scripts can execute native code. You can expose both native free functions and native delegates to scripts. On the script side, any type of callback can be a free function or an object method.

### Free Functions

Free functions should have the following signature:

```d
GsDynamic foo(void* userdata, GsDynamic[] args)
{
    if (args.length < 2)
        return gsNull();
    
    // args[0] is the object on which the function is called (null for free functions)
    
    int value = cast(int)args[1].asNumber;
    // do something with the value...
    
    return gsNull();
}
```

Free function exposing:

```
game.gscript.expose("foo", &foo);
```

Calling on the script side:

```
foo(10);
```

### Delegates

Delegates (class methods) should have the following signature:

```d
class Something
{
    GsDynamic foo(GsDynamic[] args)
    {
        if (args.length < 2)
            return gsNull();
        
        // args[0] is again the object on which the function is called
        
        int value = cast(int)args[1].asNumber;
        // do something with the value...
        
        return gsNull();
    }
}
```

Delegate exposing (inside the class instance):

```
game.gscript.expose("foo", &foo);
```

To expose a function or a delegate as an object method, use `exposeMethod`:

```
game.gscript.exposeMethod(obj, "foo", &foo);
```
