// Google Sheet lo: Extensions > Apps Script > idi paste cheyyandi
const H = ['VL','Name','Address','Phone','Lat','Lng','Updated'];
function sh() {
  const s = SpreadsheetApp.getActiveSpreadsheet();
  let t = s.getSheetByName('Parcels');
  if (!t) { t = s.insertSheet('Parcels'); t.appendRow(H); }
  return t;
}
function doGet() {
  const v = sh().getDataRange().getValues();
  const h = v.shift();
  const out = v.map(r => { const o = {}; h.forEach((k, i) => o[k] = String(r[i])); return o; });
  return ContentService.createTextOutput(JSON.stringify(out)).setMimeType(ContentService.MimeType.JSON);
}
function doPost(e) {
  const p = JSON.parse(e.postData.contents);
  const t = sh();
  const v = t.getDataRange().getValues();
  let row = -1;
  for (let i = 1; i < v.length; i++) if (String(v[i][0]) === p.VL) { row = i + 1; break; }
  const vals = [p.VL, p.Name, p.Address, "'" + p.Phone, p.Lat, p.Lng, new Date()];
  if (row > 0) t.getRange(row, 1, 1, 7).setValues([vals]); else t.appendRow(vals); // same VL = update, no duplicate
  return ContentService.createTextOutput('ok');
}
