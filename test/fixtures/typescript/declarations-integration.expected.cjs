const events = [];
function record(event) {
  events.push(event);
}
function parent() {
  record("base");
  return class {};
}
class Example extends parent() {
  static state = (record("static"), 0);
  field;
  value = (record("field"), "kept");
  constructor(value) {
    super();
    this.field = value;
    record("constructor");
  }
}
class Concrete extends Example {
  label() {
    return this.value;
  }
}
function sloppy() {
  ("use strict");
  return this === globalThis;
}
const value = new Concrete("actual");
record(value.label());
(record)("tail");
console.log(events.join(" "), sloppy());
