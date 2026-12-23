// Downloads the members in the list as a CSV file, which opens as a spreadsheet.

// Each column has a heading, and a function that finds its value.
const csvColumns = [
  ["Name", (member) => member.full_name],
  ["Student number", (member) => member.student_number],
  ["Email", (member) => member.email],
  ["Grade", (member) => member.grade],
  ["Shirt size", (member) => member.shirt_size],
  ["Role", (member) => member.role],
  ["Position", (member) => member.position],
  ["Dues", (member) => (member.dues_paid ? "Paid" : "Not paid")],
  ["Status", (member) => statusNames[member.status]],
];

function makeCsvCell(value) {
  let text = String(value ?? "");
  // A spreadsheet runs a cell that starts with one of these as a formula. Members
  // type their own names, so add a ' to make it plain text.
  if (/^\s*[=+\-@]/.test(text)) {
    text = `'${text}`;
  }
  // Inside quotes, a cell can hold commas. Two quotes in a row mean one real quote.
  return `"${text.replaceAll('"', '""')}"`;
}

function makeCsv(list) {
  const headings = csvColumns.map(([heading]) => heading);
  const rows = list.map((member) => csvColumns.map(([, findValue]) => findValue(member)));
  return [headings, ...rows].map((row) => row.map(makeCsvCell).join(",")).join("\r\n");
}

function downloadCsv() {
  // Excel needs the "\uFEFF" at the start to show letters like é correctly.
  const file = new Blob(["\uFEFF" + makeCsv(findMembers())], { type: "text/csv" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(file);
  link.download = "members.csv";
  link.click();
}

document.querySelector("#export-button").addEventListener("click", downloadCsv);
