function product(a, b, c) {
  return (a + b) * c;
}
function line() {
  return (
    42);
}
function directive() {
  ("use strict");
  return this === undefined;
}
let calls = 0;
function f() { calls++; return function () {}; }
f;
(function () { calls += 10; })();
console.log(JSON.stringify([product(1, 2, 3), line(), directive(), calls]));
