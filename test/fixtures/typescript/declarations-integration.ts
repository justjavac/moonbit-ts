declare namespace External.API {
  export interface Record {
    id: string;
  }
}
declare function consume(value: External.API.Record): void;

namespace Local {
  export type Key = string;
}

const events: string[] = [];
function record(event: Local.Key): void;
function record(event: string): void {
  events.push(event);
}

function parent() {
  record("base");
  return class {};
}

abstract class Example extends parent() {
  declare external: External.API.Record;
  abstract label(): string;
  static readonly state: number = (record("static"), 0);
  private field!: string;
  readonly value: string = (record("field"), "kept");

  constructor(value: string);
  constructor(value: string) {
    super();
    this.field = value;
    record("constructor");
  }
}
class Concrete extends Example {
  override label(): string {
    return this.value;
  }
}

function sloppy(): boolean {
  namespace TypeOnly {
    export type Result = boolean;
  }
  "use strict";
  return this === globalThis;
}

const value = new Concrete("actual");
record(value.label())
namespace ErasedBoundary {
  export interface Marker {}
}
(record)("tail");
console.log(events.join(" "), sloppy());
