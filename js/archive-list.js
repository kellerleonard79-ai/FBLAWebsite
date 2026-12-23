// Shows the archive items as cards, and filters them.

const filterForm = document.querySelector("#filter-form");

// ---------- Filters ----------

// Lists "2025" and "2025/Minutes" for an item in "2025/Minutes", so a member can
// choose the whole year.
function listFolders(item) {
  const names = item.folder.split("/");
  return names.map((name, index) => names.slice(0, index + 1).join("/"));
}

// Puts values in ABC order, and removes the ones that repeat.
function sortUnique(values) {
  return [...new Set(values)].sort((a, b) => a.localeCompare(b));
}

function fillFilter(select, values) {
  const chosen = select.value;

  // Removes every choice except the first one, which is "All".
  select.length = 1;
  sortUnique(values).forEach((value) => select.add(new Option(value, value)));

  // Keep what the member chose, unless the last item with it is gone.
  select.value = chosen;
  if (select.selectedIndex === -1) {
    select.selectedIndex = 0;
  }
}

function showFilterChoices() {
  fillFilter(filterForm.elements["filter-folder"], items.flatMap(listFolders));
  fillFilter(filterForm.elements["filter-category"], items.map((item) => item.category));
  fillFilter(filterForm.elements["filter-tag"], items.flatMap((item) => item.tags));
}

function matchesSearch(item, search) {
  const words = [item.title, item.description, item.category, item.folder, ...item.tags];
  return words.join(" ").toLowerCase().includes(search);
}

function findItems() {
  const search = filterForm.elements["filter-search"].value.trim().toLowerCase();
  const folder = filterForm.elements["filter-folder"].value;
  const category = filterForm.elements["filter-category"].value;
  const tag = filterForm.elements["filter-tag"].value;

  return items.filter((item) =>
    matchesSearch(item, search) &&
    (folder === "" || listFolders(item).includes(folder)) &&
    (category === "" || item.category === category) &&
    (tag === "" || item.tags.includes(tag)));
}

// ---------- Cards ----------

function addText(parent, tagName, text) {
  const element = document.createElement(tagName);
  element.textContent = text;
  parent.append(element);
}

function addDetails(card, item) {
  const date = new Date(item.added_at).toLocaleDateString("en-US", { dateStyle: "medium" });
  // The name is empty if the person deleted their account.
  const name = item.added_by_name || "a former member";

  const lines = [
    `Folder: ${item.folder}`,
    `Category: ${item.category}`,
    `Lowest role: ${item.lowest_role}`,
    `Added by ${name} on ${date}`,
  ];
  if (item.tags.length > 0) {
    lines.push(`Tags: ${item.tags.join(", ")}`);
  }

  const details = document.createElement("p");
  // append shows text the same safe way that textContent does.
  lines.forEach((line) => details.append(line, document.createElement("br")));
  card.append(details);
}

// The label includes the title, because "Edit" alone does not tell a screen
// reader user which item it is for.
function makeButton(text, item) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "button button-secondary button-small";
  button.textContent = text;
  button.setAttribute("aria-label", `${text} ${item.title}`);
  return button;
}

function makeOpenButton(item) {
  if (item.file_path) {
    const button = makeButton("Open", item);
    button.addEventListener("click", () => openFile(item));
    return button;
  }

  // The database only accepts links that start with https://, so none can run code.
  const link = document.createElement("a");
  link.className = "button button-secondary button-small";
  link.href = item.link;
  link.textContent = "Open";
  link.setAttribute("aria-label", `Open ${item.title}`);
  return link;
}

// The database checks this too. Here it only decides which buttons to show. Old
// officers can still see items above their role now, but cannot change them.
function canEdit(item) {
  return currentMember.permissions.includes("upload_archives") &&
    item.roles.rank <= currentMember.roles.rank &&
    (item.added_by === currentMember.id || currentMember.role === "Admin");
}

function makeCard(item) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", item.title);
  if (item.description) {
    addText(card, "p", item.description);
  }
  addDetails(card, item);

  const buttons = document.createElement("div");
  buttons.className = "button-row";
  buttons.append(makeOpenButton(item));
  if (canEdit(item)) {
    const editButton = makeButton("Edit", item);
    editButton.addEventListener("click", () => openEditForm(item, editButton));
    const deleteButton = makeButton("Delete", item);
    deleteButton.addEventListener("click", () => openDeleteQuestion(item, deleteButton));
    buttons.append(editButton, deleteButton);
  }
  card.append(buttons);
  return card;
}

function showItems() {
  const found = findItems();
  document.querySelector("#item-list").replaceChildren(...found.map(makeCard));
  document.querySelector("#item-count").textContent =
    `Showing ${found.length} of ${items.length} items.`;
}

filterForm.addEventListener("input", showItems);
// The list already changes while typing, so Enter should not reload the page.
filterForm.addEventListener("submit", (event) => event.preventDefault());
