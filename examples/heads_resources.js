// Parse with --resource-management tc39-v1; no disposal lowering is emitted yet.
using root = acquire();
for (const { value: item = 1 } of values) {
  consume(item);
}
for ([value, ...rest] of values) {
  consume(rest);
}
async function read({ input }, ...args) {
  await using resource = acquire(input);
  for await (using item of values) {
    consume(item);
  }
  for (await using item of values) {
    consume(item);
  }
  for await (await using item of values) {
    consume(item);
  }
  try {
    return resource;
  } catch ({ message = "failed" }) {
    return message;
  }
}
