function product(a: number, b: number, c: number) {
  return a + b as number * c;
}
function line() {
  return <number>
    42;
}
function directive() {
  "use strict" as string;
  return this === undefined;
}
let calls = 0;
function f() { calls++; return function () {}; }
f as unknown
(function () { calls += 10; })();
console.log(JSON.stringify([product(1, 2, 3), line(), directive(), calls]));
