const events = [];
function fail(value) {
  events.push("before");
  throw new Error(String(value));
}

try {
  fail(17);
  events.push("unreachable");
} catch (error) {
  events.push("caught", error.message);
} finally {
  events.push("finally");
}

console.log(JSON.stringify(events));
