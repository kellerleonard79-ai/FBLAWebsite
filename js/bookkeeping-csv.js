// Saves the transactions that are showing as a file. js/csv.js makes the file.

function exportTransactions() {
  const headings = ["Account", "Date", "Type", "Amount", "Note", "Added by", "Added on"];
  const rows = transactions.map((row) => [
    shownAccount.name,
    row.transaction_date,
    row.type,
    row.amount.toFixed(2),
    row.note,
    row.added_by_name || "a former member",
    new Date(row.added_at).toLocaleDateString("en-US"),
  ]);
  downloadCsv(`${shownAccount.name} transactions.csv`, [headings, ...rows]);
}

document.querySelector("#export-button").addEventListener("click", exportTransactions);
