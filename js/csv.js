// Downloads rows as a CSV file, which opens in Google Sheets and Excel.

function makeCell(value) {
  let text = String(value ?? "");
  // A spreadsheet runs text that starts with one of these symbols as a formula. An
  // apostrophe in front makes it stay as text.
  if (/^\s*[=+\-@]/.test(text)) {
    text = `'${text}`;
  }
  // Quotes keep commas and new lines inside one cell. A quote is written twice.
  return `"${text.replaceAll('"', '""')}"`;
}

// Each row is a list of values. The first row has the headings.
function downloadCsv(fileName, rows) {
  const text = rows.map((row) => row.map(makeCell).join(",")).join("\r\n");

  // Excel needs this invisible first character to show letters such as é.
  const file = new Blob(["\ufeff", text], { type: "text/csv" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(file);
  link.download = fileName;
  link.click();
  // Frees the memory that the file used.
  URL.revokeObjectURL(link.href);
}
