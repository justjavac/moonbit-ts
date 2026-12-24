export function choose<T extends number | string = string>(
  value: T,
  fallback?: T,
): T {
  return fallback === undefined ? value : fallback;
}

export const identity = <T,>(value: T): T => value;
