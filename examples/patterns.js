// Native parser/printer example: bindings, defaults, holes, computed keys and rest.
const key = "status";
const input = { items: [1, 2, 3], status: "ok", detail: true };
const { items: [first = 0, , ...rest], [key]: value, ...remaining } = input;
let copy = 0;
[copy] = input.items;
try {
  throw { message: "sample" };
} catch ({ message }) {
  console.log(message);
}
