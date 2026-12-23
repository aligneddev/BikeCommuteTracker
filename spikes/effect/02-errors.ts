// Lesson 2: expected errors are part of the type: Effect<Success, Error>.
// Run: node 02-errors.ts
import { Data, Effect } from "effect";

class NoSession extends Data.TaggedError("NoSession") { }
class BadSession extends Data.TaggedError("BadSession") { }
class BadMiles extends Data.TaggedError("BadMiles")<{ readonly miles: number }> { }

// Effect<number, NoSession>
const userId = (raw: string | null) => {
  if (raw === null)
    return Effect.fail(new NoSession());
  else if(!(Number(raw) > 0))
    return Effect.fail(new BadSession());
  else 
    return Effect.succeed(Number(raw));
}

// Effect<number, BadMiles>
const validMiles = (miles: number) =>
  miles > 0 ? Effect.succeed(miles) : Effect.fail(new BadMiles({ miles }));

// The error types combine by themselves: Effect<string, NoSession | BadMiles>
const record = (raw: string | null, miles: number) =>
  Effect.gen(function*() {
    const id = yield* userId(raw); // a failure stops here, like a throw
    const ok = yield* validMiles(miles);
    return `rider ${id} rode ${ok}`;
  });

// Handle errors by tag. Each handled tag disappears from the error type.
const safeRecord = (raw: string | null, miles: number) =>
  record(raw, miles).pipe(
    Effect.catchTag("NoSession", () => Effect.succeed("please log in")),
    // a) userId("abc") succeeds with NaN. Add a `BadSession` error for it.
    Effect.catchTag("BadSession", () => Effect.succeed("Bad Session: please log in")),
    Effect.catchTag("BadMiles", (e) => Effect.succeed(`bad miles: ${e.miles}`)),
  ); // Effect<string, never>

console.log(Effect.runSync(safeRecord("7", 4.1)));
console.log(Effect.runSync(safeRecord(null, 4.1)));
console.log(Effect.runSync(safeRecord("7", -1)));
console.log(Effect.runSync(safeRecord("adfasdf", -1)));

// Try this:
// a) userId("abc") succeeds with NaN. Add a `BadSession` error for it.
// b) Do not handle it yet, and hover safeRecord in your editor. What is its error type now? Effect<string, BadSession, never>
