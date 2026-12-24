function identity<T>(value: T): T {
  return value;
}

function echo<T>(pieces: TemplateStringsArray, value: T): T {
  return value;
}

const read = identity<string>;
const title = read("MoonBit") satisfies string;
const labels = new Map<string, string>();
labels.set("title", title);

const value: unknown = { label: labels.get("title") };
const item = value as { label: string | undefined };
const label = (<string>item.label)!;
const optional = identity?.<string>(label);
const result = echo<string>`selected: ${label}`;
