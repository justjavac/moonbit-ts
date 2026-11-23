class Base {}
class Derived extends Base {}
const Anonymous = class {};
const Named = class Inner extends Base {};
const Selected = class extends (true ? Base : Derived) {};
const instance = new (class {})();
function create(base = Base) {
  return class extends base {};
}
async function deferred(base) {
  return class extends (await base) {};
}
function* suspended() {
  return class extends (yield Base) {};
}
