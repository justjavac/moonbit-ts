import type { Row } from "model";

const renderRow = <T,>(row: T) => <UI.Row<T> value={row} />;

export function render(rows: Row[]) {
  return <UI.Table<Row> title="Rows &amp; details">
    {rows.map(renderRow)}
    <UI.Note<Row> value={rows[0]! as Row}>TypeScript stays out of this text.</UI.Note>
  </UI.Table>;
}
