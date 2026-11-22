const add = (a, b = 1) => a + b;
const select = ([head, ...tail], { value }) => ({ head, tail, value });
const prepare = async (input, ...rest) => ({ input, rest });
const curry = a => b => a + b;
function factory() {
  return (value = new.target) => () => value;
}
