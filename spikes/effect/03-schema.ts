// Lesson 3: a Schema is one definition that gives both the type and a runtime check.
// Run: node 03-schema.ts
import { Effect, Schema } from "effect";

// A trimmed version of Bike in services/bikes-api.ts
const Bike = Schema.Struct({
  bikeId: Schema.Int,
  name: Schema.String,
  serialNumber: Schema.optional(Schema.NullOr(Schema.String)),
  totalMiles: Schema.Number,
  isRetired: Schema.Boolean,
  bikeCode: Schema.String.check(Schema.isNonEmpty())
});

type Bike = typeof Bike.Type; // no separate interface to keep in sync

// unknown in, Effect<Bike, SchemaError> out
const decodeBike = Schema.decodeUnknownEffect(Bike, { errors: "all" });

const describe = (json: unknown) =>
  decodeBike(json).pipe(
    Effect.map((bike: Bike) => `${bike.name}: ${bike.totalMiles} miles`),
    Effect.catchTag("SchemaError", (e) => Effect.succeed(`bad response: ${e.message}`)),
  );

const good = { bikeId: 1, name: "Commuter", bikeCode: "RD", totalMiles: 120.5, isRetired: false };
const bad = { ...good, totalMiles: "120.5" }; // what `as Bike` would silently accept

// a) bad response: Missing key
// at ["bikeId"]
console.log("{}: " + Effect.runSync(describe({})));
// b)
console.log(" '': " + Effect.runSync(describe("")));

console.log("good: " + Effect.runSync(describe(good)));
console.log("bad: " + Effect.runSync(describe(bad)));

// Try this:
// a) Decode `{}`. How many problems does the message report?
// b) Add `bikeCode`, a string that must not be empty, and check that "" is rejected.
// c) Write `BikesResponse` with an array of Bike. Look for Schema.Array.
const BikesResponse = Schema.Struct({ bikes: Schema.Array(Bike) });
type BikesResponse = typeof BikesResponse.Type;
const decodeBikes = Schema.decodeUnknownEffect(BikesResponse, { errors: "all" });
const describeBikes = (json: unknown) =>
  decodeBikes(json).pipe(
    Effect.map((response: BikesResponse) =>
      response.bikes.map((bike: Bike) => `${bike.name}: ${bike.totalMiles} miles`)
    ),
    Effect.catchTag("SchemaError", (e) => Effect.succeed(`bad response: ${e.message}`))
  )
console.log("good Bikes: " + Effect.runSync(describeBikes({ bikes: [good] })));