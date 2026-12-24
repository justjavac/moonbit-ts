const events: string[] = [];
function fail<T>(value: T): never {
  events.push("before");
  throw new Error(String(value)) as Error;
}

try {
  fail<number>(17);
  events.push("unreachable");
} catch (error: unknown) {
  events.push("caught", (error as Error).message);
} finally {
  events.push("finally");
}

console.log(JSON.stringify(events));
