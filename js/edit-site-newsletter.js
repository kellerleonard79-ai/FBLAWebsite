// Shows the newsletter list, and saves it as a file. js/csv.js makes the file.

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

  addText(tableRow, "td", formatShortDate(row.added_at));
  addButton(addText(tableRow, "td", ""), "Delete", row.email,
    (button) => askToDeleteEmail(row.email, button));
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
  focusHeading(document.querySelector("#newsletter-title"), newsletterMessage);
}

function downloadNewsletter() {
  const rows = newsletterEmails.map((row) => [row.email, formatShortDate(row.added_at)]);
  downloadCsv("newsletter emails.csv", [["Email", "Added on"], ...rows]);
}

document.querySelector("#newsletter-download").addEventListener("click", downloadNewsletter);
