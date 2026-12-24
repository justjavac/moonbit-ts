export function render(items, attributes) {
  return (
    <Catalog.Panel title="Items &amp; notes" {...attributes}>
      <header>Latest items</header>
      <section aria-label="Items">
        {items.map((item) => (
          <Catalog.Row id={item.id} key={item.id}>
            {item.name ?? "Unnamed"}
          </Catalog.Row>
        ))}
      </section>
      <footer>{/* Footer slot */}</footer>
    </Catalog.Panel>
  );
}
