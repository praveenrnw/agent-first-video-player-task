# Blocks, invariant and predictions

1. Draw it as blocks. For each block: what goes in, what comes out, what it remembers.
   1. In: Urls goes in. Out: video plays, Remember: get and saves 10s buffer
   2. In: connection lost / Slow Network. Out: video plays, Remember: shows loaded 10s buffer
   3. In: connection lost / Slow Network. Out: video plays, Remember: shows re-connecting if no buffer loaded

**1.1**

```mermaid
flowchart LR
  I["<b>In</b><br/>Urls goes in"] --> B["<b>Block 1</b><br/>Remember:<br/>get and saves 10s buffer"] --> O["<b>Out</b><br/>video plays"]
```

**1.2**

```mermaid
flowchart LR
  I["<b>In</b><br/>connection lost / Slow Network"] --> B["<b>Block 2</b><br/>Remember:<br/>shows loaded 10s buffer"] --> O["<b>Out</b><br/>video plays"]
```

**1.3**

```mermaid
flowchart LR
  I["<b>In</b><br/>connection lost / Slow Network"] --> B["<b>Block 3</b><br/>Remember:<br/>shows re-connecting if no buffer loaded"] --> O["<b>Out</b><br/>video plays"]
```

2. Write what must always hold. Always plays video with buffer else show re-connecting and should able to play already loaded or played content

3. Write five predictions.
   1. If connection lost or network slow will play 10s of stored buffer
   2. If connection on getting buffer should have re-try and load buffer for 3 re-tries
   3. If no buffer should show re-connecting and should re-connect on load
   4. if no buffer and no connection at start shows re-connecting
   5. if video player forward and comes backward should also load the content without lag much be loaded

4. Put a number on one thing before you look it up:
   1. The player should load a 10s video buffer.
   2. It should have 3 failed retries on a failed network buffer load in the background.

5. Check two predictions and your number.
   1. I took all of them, and it seems the 3 retries and the 10s buffer counts are wrong.

6. Write down what you got wrong and what you believed that was not true.
   1. I noted it in the predictions before the plan was implemented, but I didn't change the plan or check whether it raised any questions or suggestions, and it didn't raise any. I also added unit and other tests to get the success metrics from the plan, but it seems I specified only a few success tests, so I suggest writing more of them at the plan level.
