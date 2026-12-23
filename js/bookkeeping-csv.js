// Saves the transactions that are showing as a CSV file, which opens in
// Google Sheets and Excel.

// A spreadsheet runs text that starts with one of these symbols as a formula. An
// apostrophe in front makes it stay as text.
function makeTextSafe(text) {
  return /^\s*[=+\-@]/.test(text) ? `'${text}` : text;
}

// Quotes keep commas and new lines inside one cell. A quote is written twice.
function makeCell(value) {
  return `"${makeTextSafe(String(value)).replaceAll('"', '""')}"`;
}

function makeCsv(account, rows) {
  const lines = [
    ["Account", "Date", "Type", "Amount", "Note", "Added by", "Added on"],
    ...rows.map((row) => [
      account.name,
      row.transaction_date,
      row.type,
      row.amount.toFixed(2),
      row.note,
      row.added_by_name || "a former member",
      new Date(row.added_at).toLocaleDateString("en-US"),
    ]),
  ];
  return lines.map((cells) => cells.map(makeCell).join(",")).join("\r\n");
}

function exportTransactions() {
  // Excel needs this invisible first character to show letters such as é.
  const file = new Blob(["\ufeff", makeCsv(shownAccount, transactions)], { type: "text/csv" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(file);
  link.download = `${shownAccount.name} transactions.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
}

document.querySelector("#export-button").addEventListener("click", exportTransactions);
