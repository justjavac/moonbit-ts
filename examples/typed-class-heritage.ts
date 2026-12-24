interface Named {
  name: string;
}

function makeBase() {
  console.log('base');
  return class Base<U> {
    name = 'box';
  };
}

abstract class Box<T> extends makeBase()<T> implements Named {}
class Concrete extends Box<string> {}

const value = new Concrete();
console.log(value.name);
