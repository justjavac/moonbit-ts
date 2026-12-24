declare enum Status {
  Ready,
  Done = 2,
}

declare module "catalog" {
  export interface Item {
    id: number;
  }
}

namespace Model.Keys {
  export type Key = "id";
}

const key: Model.Keys.Key = "id";
console.log(key);
