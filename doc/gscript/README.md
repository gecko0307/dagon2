# GScript3 Overview

GScript3 is a concurrent dynamically-typed scripting language for D aimed at easy embedding and extending. Dagon 2 includes GScript3 virtual machine as part of the `BaseGame` class.

## Why GScript3?

Most popular scripting engines are too cumbersome for embedding in languages other than C/C++. They also come with lots of architectural quirks, heavy runtimes and verbose APIs. GScript3 is designed to be:

- **Simple** - easy to embed into any D application with minimal effort, as well as to "compile" into standalone executables;
- **Lightweight** - a minimalistic VM with no hidden GC costs;
- **Concurrent** - built-in green threads/coroutines;
- **Extensible** - enables host applications to expose their functions and define specialized runtime objects;
- **Familiar** - concise, JavaScript-like syntax.

## Features

GScript3 is a curly-bracket language heavily influenced by JavaScript, but it provides many unique features typically not found in popular scripting languages.

- GScript3 supports all standard features like functions, variables, external symbols and calls.
- The language is dynamically-typed. Variables can hold values of any type. Supported types are null, number, string, array, object, function, error and vector.
- The language is object-oriented and relies on prototype-based inheritance. Objects are created from other objects (prototypes), and property lookup follows the prototype chain: it first checks the object itself; if not found, it falls back to the prototype. Objects can have methods (function properties) that always implicitly receive a reference to object itself as a first argument when called.
- GScript3 is concurrent and implements a hybrid cooperative/preemptive multitasking. Threads are lightweight "green threads" managed by a scheduler built into the VM. Each thread is also a coroutine and may return a value (yield) multiple times. There are thread synchronization primitives (`await`, `sync`, Go-like channels).
- Isolated arenas. By default threads allocate their dynamic data in isolated local heaps. Thread-local reference types (objects, arrays, dynamically constructed strings) are not allowed to escape outside the thread's context. Using `shared` keyword you can explicitly create data in the global heap to safely escape references. Escape checker disallows passing thread-local data to external functions, but this can be unsafely bypassed using `escape` keyword.
- Error handling is done via an exception-like mechanism. Any thread can be terminated using `raise` keyword, yielding an arbitrary value, which is usually an error value, but can be anything; the semantics of raising is application-specific.
- AST macros. Macro is a symbolic name for an abstract expression. It is inserted (expanded) to the AST at the point where it is referenced. This feature allows to define compile-time constants and parametrized expressions.

## Basic Usage

Scripts are compiled and executed with `BaseGame` class methods:

- `GScript compileScript(string path)` - compiles a script without running it. Returns a `GScript` object with bytecode that can be executed or serialized to a file. `path` is virtual.
- `void runScript(ref GScript script)` - runs a script.

Example:

```d
GScript script = game.compileScript("scripts/hello.gs");
game.runScript(script);
script.free(); // When it is not needed anymore
```

## Script Methods and Events

The idiomatic and recommended way to integrate script-based logic into a game is through inversion of control, via Dagon's event system. This can be achieved by registering event handlers in scripts. For example, the following code in GScript subscribes to key-press events:

```
game.onKeyDown = func(key)
{
    logInfo(key);
};
```

To trigger such events, call `BaseGame.triggerScriptEvent` method:

```d
override void onKeyDown(int key)
{
    game.triggerScriptEvent("onKeyDown", gsNumber(key));
}
```

`game` is Dagon's built-in global object, but you can add your own:

```d
GsObject* player = game.createGlobalScriptObject("player");
gsObjSet(player, "name", gsString("John Doe"));
```

It will be available to scripts as `player`:

```
player.init = func()
{
    logInfo(player.name); // prints "John Doe" to the log
};
```

Then you can run `player.init` in the game:

```
game.callScriptMethod(player, "init");
```

## Exposing D Functions to Scripts

TODO

## Script Libraries

TODO
