// Shows the tables on the members page, and filters the list of members.

const filterForm = document.querySelector("#filter-form");
const statusNames = { pending: "Pending", active: "Active", graduated: "Graduated" };

// ---------- Filters ----------

function showPositionChoices() {
  const select = filterForm.elements["filter-position"];
  const chosen = select.value;
  const positions = members.map((member) => member.position).filter((position) => position);

  // Removes every choice except the first one, which is "All". Set removes the
  // positions that repeat.
  select.length = 1;
  [...new Set(positions)].sort().forEach((name) => select.add(new Option(name, name)));

  // Keep what was chosen, unless nobody has that position anymore.
  select.value = chosen;
  if (select.selectedIndex === -1) {
    select.selectedIndex = 0;
  }
}

function findMembers() {
  const search = filterForm.elements["filter-name"].value.trim().toLowerCase();
  const grade = filterForm.elements["filter-grade"].value;
  const position = filterForm.elements["filter-position"].value;
  // Only admins get members who are not active, so only they see this filter.
  const status = isAdmin() ? filterForm.elements["filter-status"].value : "";

  return members.filter((member) =>
    member.full_name.toLowerCase().includes(search) &&
    (grade === "" || member.grade === Number(grade)) &&
    (position === "" || member.position === position) &&
    (status === "" || member.status === status));
}

// ---------- Tables ----------

// textContent shows typed code as plain text, so it cannot run.
function addCell(row, text) {
  const cell = document.createElement("td");
  cell.textContent = text;
  row.append(cell);
}

// The name is the heading of its row, so screen readers say it with each cell.
function addNameCell(row, member) {
  const cell = document.createElement("th");
  cell.scope = "row";
  if (isAdmin()) {
    const link = document.createElement("a");
    link.href = `/pages/profile.html?member=${member.id}`;
    link.textContent = member.full_name;
    cell.append(link);
  } else {
    cell.textContent = member.full_name;
  }
  row.append(cell);
}

function makeMemberRow(member) {
  const row = document.createElement("tr");
  addNameCell(row, member);
  addCell(row, member.grade || "None");
  addCell(row, member.position || "None");
  if (isAdmin()) {
    addCell(row, member.role);
    addCell(row, member.student_number);
    addCell(row, member.dues_paid ? "Paid" : "Not paid");
    addCell(row, statusNames[member.status]);
  }
  return row;
}

// The label includes the name, because "Approve" alone does not tell a screen
// reader user who it is for.
function makeButton(text, member, open) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "button button-secondary button-small";
  button.textContent = text;
  button.setAttribute("aria-label", `${text} ${member.full_name}`);
  button.addEventListener("click", () => open(member, button));
  return button;
}

function makeWaitingRow(member) {
  const row = document.createElement("tr");
  addNameCell(row, member);
  addCell(row, member.student_number);
  addCell(row, member.grade || "None");
  addCell(row, member.email);

  const buttons = document.createElement("div");
  buttons.className = "button-row";
  buttons.append(
    makeButton("Approve", member, openApproveForm),
    makeButton("Reject", member, openDeleteQuestion));
  const cell = document.createElement("td");
  cell.append(buttons);
  row.append(cell);
  return row;
}

function showMembers() {
  const found = findMembers();
  document.querySelector("#member-rows").replaceChildren(...found.map(makeMemberRow));
  document.querySelector("#member-count").textContent =
    `Showing ${found.length} of ${members.length} members.`;
}

// General members never get pending members, so they never see this table.
function showWaiting() {
  const waiting = members.filter((member) => member.status === "pending");
  document.querySelector("#waiting-rows").replaceChildren(...waiting.map(makeWaitingRow));
  document.querySelector("#waiting").hidden = waiting.length === 0;
}

filterForm.addEventListener("input", showMembers);
// The list already changes while typing, so Enter should not reload the page.
filterForm.addEventListener("submit", (event) => event.preventDefault());
