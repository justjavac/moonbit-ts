async function fetchValue(loader) {
  return await loader();
}

function* enumerate(values) {
  for (let index = 0; index < values.length; index++) {
    yield values[index];
  }
}

async function* loadValues(loader) {
  yield await loader();
  yield* enumerate([1, 2]);
}

const make = async () => await fetchValue(() => 1);
const ready = await make();
