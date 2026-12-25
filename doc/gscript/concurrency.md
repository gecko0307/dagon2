# GScript3 Concurrency Model

The terms "concurrency", "multitasking" and "multithreading" describe the same feature of GScript. It means that the virtual machine can execute more than one script in parallel.

GScript3 implements a hybrid multitasking model that combines both cooperative and preemptive approaches.

The multitasking is preemptive in the sense that the machine constantly switches between threads, creating the illusion of simultaneous execution—much like a process scheduler in an operating system.

The multitasking is cooperative in that each thread can voluntarily suspend its own execution using the `yield` statement, returning control to the calling code. Consequently, threads in GScript3 also function as coroutines: they are re-entrant and can return values multiple times.

> **Note:** multithreading is a powerful but dangerous tool. It is easy to make mistakes when using threads carelessly.

## Synchronization

In a multithreaded program, synchronization is necessary to prevent data races—situations where the outcome of an algorithm depends on the execution order of concurrent operations. Threads must synchronize at specific points; the language provides two primary primitives for this purpose: `await` and `sync`.

Both mechanisms are designed for a scenario in which one thread creates and manages another, with no involvement from third parties.

The `yield` instruction always suspends the execution of the callee thread. The caller thread, which requires synchronization, waits for yields/returns and decides what to do next:

- `await` retrieves a value and immediately resumes the execution of the callee thread. This approach is optimal for passively receiving intermediate results, where the initiating thread performs no additional operations.
- `sync` retrieves a value but does not resume the called thread. This is necessary if the caller should do something important before the callee continues it job (in other words, if the caller should enter a critical section). Subsequently, the called thread must be resumed using the `resume` method.

A simple example of `await` is downloading files; it only needs progress reports:

```
const downloader = {
    run: func(self, files)
    {
        self.done = 0;

        while(self.done < files.length)
        {
            download(files[self.done]);
            self.done += 1;
            yield self.done; // report progress
        }

        return "all downloads finished";
    }
};

const files = ["users.csv", "orders.csv", "products.csv"];
const loading = spawn(downloader, files) downloader.run;

while(loading.running)
{
    // Take the value and let the downloader continue immediately.
    // The next file downloads while we print.
    print await loading;
}

loading.release();
```

An example of `sync` is a buffered reader that allows to process data in batches:

```
const reader = {
    run: func(self, records, batchSize)
    {
        self.buffer = [];
        self.pos = 0;

        while(self.pos < records.length)
        {
            self.buffer ~= records[self.pos];
            self.pos += 1;

            if(self.buffer.length == batchSize || self.pos == records.length)
            {
                yield self.buffer.length; // a batch is ready
                self.buffer = []; // clear the buffer
            }
        }

        return 0; // nothing left to save
    }
};

const records = ["ann", "bob", "cat", "dan", "eve"];
const reading = spawn(reader, records, 2) reader.run;

while(reading.running)
{
    const count = sync reading; // the reader stays suspended

    if (count > 0)
    {
        processData(reader.buffer); // safe: nobody is changing it
        print count; // 2, 2, 1
    }

    reading.resume(); // now the buffer may be cleared
}

reading.release();
```

## Channels

`yield`, paired with `await` or `sync`, is one-directional: the callee thread can only yield itself but doesn't accept yield values from the caller. To make a bi-directional synchronized communication possible, channels was added. Their use cases are mostly situations where both threads are equal. When `send` is called on a channel, the first thread is blocked until the message is received by the second thread. When `receive` is called, the second thread is blocked until there is a message from the first thread is available.

A usage example of channels is when a buyer and a seller haggling, where neither side is in charge:

```
const ch = global.channel();

const buyer = spawn func
{
    let offer = 60;

    while (true)
    {
        ch.send(offer);
        if (ch.receive() == "deal") break;
        offer += 10; // raise the offer
    }
};

const seller = spawn func
{
    let price = 100;

    while (true)
    {
        const offer = ch.receive();

        if (offer >= price)
        {
            ch.send("deal");
            print "sold for " ~ string(offer); // sold for 80
            break;
        }

        ch.send("no");
        price -= 10; // lower the asking price
    }
};
```

The order of operations matters. The buyer does `send`, then `receive`, and the seller does the reverse. If both started with `send`, each would wait for the other to `receive`, causing a deadlock.
