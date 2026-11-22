function select([first, ...tail], { fallback = first } = {}, ...others) {
  return fallback;
}

const factory = function named(value = new.target, ...rest) {
  return function (next = value) {
    return next;
  };
};

const construct = new function Record({ value } = {}) {
  return value;
}({ value: 1 });
