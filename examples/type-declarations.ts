interface Named {
  readonly name: string;
}

interface Item extends Named {
  readonly quantity: number;
}

export type ItemName = Item['name'];

const item: Item = { name: 'paper', quantity: 3 };
console.log(item.name, item.quantity);
