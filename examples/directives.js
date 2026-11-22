// Parse or print with --source-type script.
function strict(value) {
  "use strict";
  return value;
}
function sloppy(value, value) {
  ("use strict");
  with (object) debugger;
}
if (ready) function branch() {}
else function alternate() {}
