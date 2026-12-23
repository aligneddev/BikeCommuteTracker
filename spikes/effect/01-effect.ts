// Lesson 1: an Effect is a description of work. Nothing happens until you run it.
// Run: node 01-effect.ts
import { Effect } from "effect";

// Data and calculation: plain TypeScript, no Effect needed.
const rides = [3.2, 5.0, 4.1];
const totalMiles = (miles: ReadonlyArray<number>) => miles.reduce((a, b) => a + b, 0);

// Actions, described as values.
const readRides = Effect.sync(() => {
  console.log("  (reading rides)");
  return rides;
});

const report = readRides.pipe(
  Effect.map(totalMiles), // apply a calculation to the result
  Effect.flatMap((total) => Effect.sync(() => console.log(`  total: ${total.toFixed(1)}`))), // then another action
);

// The same thing with generator syntax, which reads like async/await.
const reportGen = Effect.gen(function* () {
  const miles = yield* readRides;
  console.log(`  total: ${totalMiles(miles).toFixed(1)}`);
});

console.log("1. built two effects, nothing has run yet");

console.log("2. running report");
Effect.runSync(report);

console.log("3. running reportGen twice");
Effect.runSync(reportGen);
Effect.runSync(reportGen);

// Try this:
// a) Comment out every runSync. What prints? undefined
// b) Write `longestRide`: an Effect that reads the rides and succeeds with the largest one.
//    Print it with: console.log(Effect.runSync(longestRide))
const longestRide = Effect.gen(function*() {
  const miles = yield* readRides;
  return miles.reduce((a, b) => a > b ? a : b, 0)
});
console.log(Effect.runSync(longestRide))

const longest = (miles: ReadonlyArray<number>) => Math.max(0, ...miles);
const longestRide2 = readRides.pipe(Effect.map(longest));
console.log(Effect.runSync(longestRide2))