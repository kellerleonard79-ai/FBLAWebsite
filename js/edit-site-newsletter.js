// Shows the newsletter list, and saves it as a CSV file, which opens in Google
// Sheets and Excel.

const newsletterMessage = document.querySelector("#newsletter-message");

let newsletterEmails = [];

// Supabase sends at most 1,000 rows at a time, so keep asking until none are left.
async function loadAllEmails() {
  const rows = [];
  let newRows;

  do {
    const { data, error } = await database
      .from("newsletter_emails")
      .select("*")
      .order("added_at", { ascending: false })
      // Keeps the order the same every time, so no row is skipped or repeated.
      .order("email")
      .range(rows.length, rows.length + 999);
    if (error) {
      throw error;
    }
    newRows = data;
    rows.push(...newRows);
  } while (newRows.length > 0);

  return rows;
}

function makeEmailRow(row) {
  const tableRow = document.createElement("tr");
  const heading = addText(tableRow, "th", row.email);
  heading.scope = "row";
  // Lets a long address wrap, so the table does not get very wide.
  heading.style.whiteSpace = "normal";
  heading.style.overflowWrap = "anywhere";
  heading.style.minWidth = "12rem";

  addText(tableRow, "td", formatDate(row.added_at));
  addButton(addText(tableRow, "td", ""), "Delete", row.email,
    (button) => askToDeleteEmail(row, button));
  return tableRow;
}

async function loadNewsletter() {
  try {
    newsletterEmails = await loadAllEmails();
  } catch (error) {
    console.error(error);
    showMessage(newsletterMessage, "error",
      "Error: the newsletter list could not load. Check your internet and reload the page.");
    return;
  }

  const isEmpty = newsletterEmails.length === 0;
  document.querySelector("#newsletter-rows").replaceChildren(...newsletterEmails.map(makeEmailRow));
  document.querySelector("#newsletter-table").hidden = isEmpty;
  document.querySelector("#newsletter-download").disabled = isEmpty;
  document.querySelector("#newsletter-count").textContent =
    isEmpty ? "Nobody is on the list yet." : `Emails: ${newsletterEmails.length}`;
}

async function showNewsletterChanges(text) {
  showMessage(newsletterMessage, "success", text);
  await loadNewsletter();
  // The button that was pressed is gone, so move keyboard focus to the heading.
  document.querySelector("#newsletter-title").focus();
}

// ---------- CSV file ----------

// Quotes keep each value in one cell. A quote inside is written twice.
function makeCell(text) {
  // A spreadsheet runs text that starts with one of these symbols as a formula. An
  // apostrophe in front makes it stay as text.
  const safeText = /^[=+\-@]/.test(text) ? `'${text}` : text;
  return `"${safeText.replaceAll('"', '""')}"`;
}

function downloadNewsletter() {
  const lines = [
    ["Email", "Added on"],
    ...newsletterEmails.map((row) => [row.email, formatDate(row.added_at)]),
  ];
  const text = lines.map((cells) => cells.map(makeCell).join(",")).join("\r\n");

  // Excel needs this invisible first character to show letters such as é.
  const file = new Blob(["\ufeff", text], { type: "text/csv" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(file);
  link.download = "newsletter emails.csv";
  link.click();
  URL.revokeObjectURL(link.href);
}

document.querySelector("#newsletter-download").addEventListener("click", downloadNewsletter);
