// Compile this source with the native CLI; patterns are validated, never executed.
const legacy = /(?<word>a|[b-d])+\k<word>(?i-m:a){1,3}?/;
const unicode = /(?<word>\p{Script=Tai_Yo}|😀)\k<word>/u;
const sets = /[[\q{a|b}]&&\p{ASCII}]/v;

function select(pattern = /a/u) {
  return () => pattern;
}

class Patterns {
  field = /[[a]--[b]]/v;
  describe(pattern = /\p{L}/u) {
    return `${pattern.source}:${/a/.source}`;
  }
}
