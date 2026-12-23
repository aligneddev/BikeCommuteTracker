// Lesson 4: wrap a Promise, then add retry and timeout without touching it.
// Run: node 04-retry.ts
import { Data, Effect, Schedule } from "effect";

class NetworkError extends Data.TaggedError("NetworkError")<{ readonly reason: string }> {}

// A fake fetch: fails `failures` times, then answers after `delayMs`.
const fakeFetch = (failures: number, delayMs: number) => {
  let calls = 0;
  return (): Promise<string> => {
    calls += 1;
    console.log(`  call ${calls}`);
    return new Promise((resolve, reject) =>
      setTimeout(() => (calls > failures ? resolve("bikes!") : reject(new Error("offline"))), delayMs),
    );
  };
};

// tryPromise turns a rejected Promise into a typed error.
const request = (fetcher: () => Promise<string>) =>
  Effect.tryPromise({
    try: fetcher,
    catch: (e) => new NetworkError({ reason: String(e) }),
  });

// Each step wraps the effect before it, so order matters.
const robust = (fetcher: () => Promise<string>) =>
  request(fetcher).pipe(
    Effect.timeout("100 millis"), // limit for ONE attempt 
    Effect.retry({ times: 3, schedule: Schedule.exponential("10 millis") }), // b) while: (e) => e._tag === "NetworkError" }),
    Effect.catchTag("NetworkError", (e) => Effect.succeed(`gave up: ${e.reason}`)),
    Effect.catchTag("TimeoutError", () => Effect.succeed("gave up: too slow")),
  );

// runPromise, not runSync: this work is asynchronous.
for (const [label, fetcher] of [
  ["flaky", fakeFetch(2, 10)],
  ["down", fakeFetch(99, 10)],
  ["slow", fakeFetch(0, 500)],
] as const) {
  console.log(label);
  console.log(await Effect.runPromise(robust(fetcher)));
}

// Try this:
// a) Move the timeout line below the retry line. What does the limit cover now?
// only too slow, down doesn't show offline, retries add up to more than 100ms
// The comment // limit for ONE attempt is wrong once you move the line. You can use both: one timeout above retry for each attempt and another below it for the overall limit. ~ Claude
// b) Retry only NetworkError, not timeouts. Look for the `while` option of Effect.retry.
// , while: (e) => e._tag === "NetworkError" Slow only makes one call after this
