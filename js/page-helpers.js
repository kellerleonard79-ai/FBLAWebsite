// Small jobs that many pages share: showing dates, adding things to the page, and
// saving rows. A page must load this before its own files.

// How an error ends when nothing was changed. Logging in again helps if the login ran out
// while the page was open.
const retryText = "Check your internet and try again. If it still does not work, reload the " +
  "page and log in again.";

// The same for a form, where reloading the page would erase what they typed.
const retryFormText = "Check your internet and try again. If it still does not work, copy " +
  "your text, reload the page, and log in again.";

const saveErrorText = `Error: this was not saved. ${retryFormText}`;

// ---------- Dates and times ----------

// Without a time, the browser would treat the date as London time, and show the
// day before in Florida.
function formatDate(date) {
  return new Date(`${date}T00:00`).toLocaleDateString("en-US", { dateStyle: "full" });
}

// Turns "15:00:00" into "3:00 PM". The day does not matter here.
function formatTime(time) {
  return new Date(`2000-01-01T${time}`).toLocaleTimeString("en-US", { timeStyle: "short" });
}

// Today's date where the member is, written like 2026-01-31. Canadian dates are
// already written that way.
function getToday() {
  return new Date().toLocaleDateString("en-CA");
}

// ---------- Adding things to the page ----------

// textContent shows typed code as plain text, so it cannot run.
function addText(parent, tagName, text) {
  const element = document.createElement(tagName);
  element.textContent = text;
  parent.append(element);
  return element;
}

// "description" tells screen reader users what the button is for, because "Edit"
// alone does not.
function addButton(parent, text, description, whenClicked) {
  const button = addText(parent, "button", text);
  button.type = "button";
  button.className = "button button-secondary button-small";
  button.setAttribute("aria-label", `${text}: ${description}`);
  button.addEventListener("click", () => whenClicked(button));
  return button;
}

// A link that looks like a button. The database only accepts links that start with
// https://, so none can run code.
function addOpenLink(parent, text, address) {
  const link = addText(parent, "a", text);
  link.className = "button button-secondary button-small";
  link.href = address;
  return link;
}

// Such as "Casey Class, Junior Class President, 11th grade". Many members have no
// position, and the adviser has no grade.
function describePerson(person) {
  const parts = [person.full_name];
  if (person.member_position) {
    parts.push(person.member_position);
  }
  if (person.grade) {
    parts.push(`${person.grade}th grade`);
  }
  return parts.join(", ");
}

// Says how many cards or rows a search found. "what" is a word such as "items".
function describeCount(foundCount, totalCount, what) {
  if (foundCount === 0 && totalCount > 0) {
    return "Nothing matches. Try another search.";
  }
  return `Showing ${foundCount} of ${totalCount} ${what}.`;
}

// ---------- Changing the database ----------

// In both of these, "single" gives an error if no row changed. Without it, a blocked
// change would look like it worked.

// "editedRow" is null when adding a new row.
function saveRow(tableName, row, editedRow) {
  const table = database.from(tableName);
  const request = editedRow ? table.update(row).eq("id", editedRow.id) : table.insert(row);
  return request.select("id").single();
}

function deleteRow(tableName, id) {
  return database.from(tableName).delete().eq("id", id).select("id").single();
}
