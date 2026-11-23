class Fields {
  value;
  #private = 1;
  static count = 0;
  static #cache = source;
  [key] = value in table;
  ['name'] = 'value';
  1n = 2;
  target = () => new.target;
  inherited = () => super.value;
  ordinary = function () { return arguments; };
}

async function computed() {
  return class {
    [await key] = 1;
    value = async () => await source;
  };
}
