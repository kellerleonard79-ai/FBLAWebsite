// Downloads the members in the list as a file. js/csv.js makes the file.

function exportMembers() {
  const headings = ["Name", "Student number", "Email", "Grade", "Shirt size", "Role",
    "Position", "Dues", "Status"];
  const rows = findMembers().map((member) => [
    member.full_name,
    member.student_number,
    member.email,
    member.grade,
    member.shirt_size,
    member.role,
    member.position,
    member.dues_paid ? "Paid" : "Not paid",
    statusNames[member.status],
  ]);
  downloadCsv("members.csv", [headings, ...rows]);
}

document.querySelector("#export-button").addEventListener("click", exportMembers);
