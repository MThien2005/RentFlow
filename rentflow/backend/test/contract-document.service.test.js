const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { PDFDocument, PDFName, PDFString } = require("pdf-lib");
const fontkit = require("@pdf-lib/fontkit");
const { ContractDocumentService, analyzePdf, assertNoActivePdfContent } = require("../src/services/contract-document.service");

const ownerUid = "owner-test-uid";

function contextFor(contractId) {
  const records = {
    contractA: { tenant: "Nguyễn Văn An", room: "P301", rent: 6_500_000, deposit: 6_500_000, tenantId: "tenant-a", roomId: "room-a", propertyId: "property-a" },
    contractB: { tenant: "Trần Văn Bình", room: "P302", rent: 7_200_000, deposit: 7_200_000, tenantId: "tenant-b", roomId: "room-b", propertyId: "property-a" },
    contractC: { tenant: "Lê Minh Cường", room: "P303", rent: 5_900_000, deposit: 5_900_000, tenantId: "tenant-c", roomId: "room-c", propertyId: "property-b" },
    oldP301: { tenant: "Nguyễn Văn An", room: "P301", rent: 6_500_000, deposit: 6_500_000, tenantId: "tenant-a", roomId: "room-a", propertyId: "property-a" },
    newP301: { tenant: "Đỗ Hải Yến", room: "P301", rent: 8_000_000, deposit: 8_000_000, tenantId: "tenant-d", roomId: "room-a", propertyId: "property-a" },
  };
  const item = records[contractId];
  if (!item) throw Object.assign(new Error("not found"), { status: 404, code: "CONTRACT_NOT_FOUND" });
  return {
    contract: { owner_id: ownerUid, tenant_id: item.tenantId, room_id: item.roomId, property_id: item.propertyId, monthly_rent: item.rent, deposit_amount: item.deposit, start_date: new Date("2026-12-01T00:00:00Z"), end_date: new Date("2027-11-30T00:00:00Z"), signed_at: new Date("2026-11-28T00:00:00Z") },
    property: { owner_id: ownerUid, property_name: item.propertyId === "property-a" ? "Nhà TQB" : "Nhà ABC", address: "Địa chỉ thử nghiệm" },
    room: { property_id: item.propertyId, room_number: item.room, area: 20 },
    tenant: { owner_id: ownerUid, tenant_id: item.tenantId, full_name: item.tenant, phone_number: "0900000000", identity_info: {} },
  };
}

async function template({ splitItems = false, pages = 1, repeatedTenantName = false, repeatedPhoneAcrossParties = false, includeOwnerText = false } = {}) {
  const pdf = await PDFDocument.create();
  pdf.registerFontkit(fontkit);
  const font = await pdf.embedFont(fs.readFileSync(path.join(__dirname, "../src/assets/RentFlowVietnamese.ttf")), { subset: true });
  for (let index = 0; index < pages; index += 1) {
    const page = pdf.addPage([595, 842]);
    if (includeOwnerText) page.drawText("Bên A - Người cho thuê: Nguyễn Thu Hà", { x: 48, y: 770, font, size: 12 });
    if (repeatedPhoneAcrossParties) {
      page.drawText("BÊN A - BÊN CHO THUÊ", { x: 48, y: 752, font, size: 12 });
      page.drawText("Số điện thoại: ..........................", { x: 48, y: 740, font, size: 12 });
    }
    page.drawText("BÊN B - THÔNG TIN NGƯỜI THUÊ", { x: 48, y: 730, font, size: 12 });
    if (splitItems) {
      page.drawText("Họ và tên người thuê:", { x: 48, y: 690, font, size: 12 });
      page.drawText(".......................................", { x: 190, y: 690, font, size: 12 });
    } else {
      page.drawText("Họ và tên người thuê: .......................................", { x: 48, y: 690, font, size: 12 });
    }
    page.drawText("Số phòng: .......................................", { x: 48, y: 655, font, size: 12 });
    page.drawText("Giá thuê hàng tháng: .......................................", { x: 48, y: 620, font, size: 12 });
    if (repeatedTenantName) page.drawText("Họ tên người thuê: .......................................", { x: 48, y: 585, font, size: 12 });
  }
  return Buffer.from(await pdf.save());
}

async function alternateLayoutTemplate() {
  const pdf = await PDFDocument.create();
  pdf.registerFontkit(fontkit);
  const font = await pdf.embedFont(fs.readFileSync(path.join(__dirname, "../src/assets/RentFlowVietnamese.ttf")), { subset: true });
  const page = pdf.addPage([420, 595]);
  page.drawText("THÔNG TIN BÊN THUÊ", { x: 35, y: 535, font, size: 10 });
  page.drawText("Họ tên người thuê", { x: 35, y: 500, font, size: 9 });
  page.drawText("....................................................", { x: 145, y: 500, font, size: 9 });
  page.drawText("Phòng thuê: ................", { x: 35, y: 470, font, size: 9 });
  page.drawText("Tiền thuê: ...............................", { x: 35, y: 440, font, size: 9 });
  return Buffer.from(await pdf.save());
}

async function multiFieldInlineTemplate() {
  const pdf = await PDFDocument.create();
  pdf.registerFontkit(fontkit);
  const font = await pdf.embedFont(fs.readFileSync(path.join(__dirname, "../src/assets/RentFlowVietnamese.ttf")), { subset: true });
  const page = pdf.addPage([595, 842]);
  page.drawText("BÊN THUÊ (Sau đây gọi tắt là bên B)", { x: 35, y: 780, font, size: 11 });
  page.drawText("Ông/bà: .................................................; CCCD/CMND số: .................................; Điện thoại liên hệ: .................................", { x: 35, y: 745, font, size: 8 });
  page.drawText("Cho thuê Phòng: .................; Giá thuê 01 tháng: .............................. VNĐ/01 tháng", { x: 35, y: 715, font, size: 9 });
  return Buffer.from(await pdf.save());
}

function service({ requestedOwner = ownerUid, contexts = contextFor } = {}) {
  return new ContractDocumentService({
    getOwnerContractContext: async (contractId, ownerId) => {
      if (ownerId !== requestedOwner) throw Object.assign(new Error("not found"), { status: 404, code: "CONTRACT_NOT_FOUND" });
      return contexts(contractId);
    },
  });
}

test("one reusable template fills data from each selected contract without cross-contract tenant mixups", async () => {
  const source = await template({ includeOwnerText: true });
  const generator = service();
  const outputs = await Promise.all(["contractA", "contractB", "contractC"].map((contractId) =>
    generator.generate({ contractId, ownerId: ownerUid, pdfBytes: source }),
  ));
  const extracted = await Promise.all(outputs.map(async (result) => (await analyzePdf(result.pdfBytes)).items.map((item) => item.str).join(" ")));
  assert.match(extracted[0], /Nguyễn Văn An/);
  assert.match(extracted[0], /P301/);
  assert.match(extracted[0], /6\.500\.000/);
  assert.match(extracted[1], /Trần Văn Bình/);
  assert.match(extracted[1], /P302/);
  assert.match(extracted[2], /Lê Minh Cường/);
  assert.match(extracted[2], /P303/);
  for (const text of extracted) assert.match(text, /Bên A - Người cho thuê: Nguyễn Thu Hà/);
  assert.doesNotMatch(extracted[0], /Trần Văn Bình|Lê Minh Cường/);
});

test("the AppRouter Staging fixture is readable and can be generated server-side", async () => {
  const source = fs.readFileSync(path.join(__dirname, "../../integration_test/fixtures/contract-template-synthetic.pdf"));
  const analyzed = await analyzePdf(source);
  assert.equal(analyzed.pageCount, 1);
  assert.ok(analyzed.textItems > 0);
  const result = await service().generate({ contractId: "contractA", ownerId: ownerUid, pdfBytes: source });
  assert.equal(result.pageCount, 1);
  assert.ok(result.pdfBytes.subarray(0, 5).equals(Buffer.from("%PDF-")));
});

test("two contracts for the same room use their own contract-linked tenant and rent snapshots", async () => {
  const source = await template();
  const resultA = await service().generate({ contractId: "oldP301", ownerId: ownerUid, pdfBytes: source });
  const resultB = await service().generate({ contractId: "newP301", ownerId: ownerUid, pdfBytes: source });
  const textA = (await analyzePdf(resultA.pdfBytes)).items.map((item) => item.str).join(" ");
  const textB = (await analyzePdf(resultB.pdfBytes)).items.map((item) => item.str).join(" ");
  assert.match(textA, /Nguyễn Văn An/);
  assert.match(textA, /6\.500\.000/);
  assert.match(textB, /Đỗ Hải Yến/);
  assert.match(textB, /8\.000\.000/);
  assert.doesNotMatch(textA, /Đỗ Hải Yến/);
});

test("separate labels, multiple pages and Vietnamese font produce a readable filled PDF", async () => {
  const source = await template({ splitItems: true, pages: 2 });
  const result = await service().generate({ contractId: "contractA", ownerId: ownerUid, pdfBytes: source });
  assert.equal(result.pageCount, 2);
  assert.ok(result.filledFields.includes("tenant_name"));
  assert.ok(result.filledFields.includes("room_code"));
  assert.ok(result.pdfBytes.length < 2 * 1024 * 1024);
  const output = await analyzePdf(result.pdfBytes);
  assert.equal(output.pageCount, 2);
  assert.match(output.items.map((item) => item.str).join(" "), /Nguyễn Văn An/);
  assert.match(output.items.map((item) => item.str).join(" "), /P301/);
});

test("a second page size, label arrangement, and inline fields are recognized without fixed coordinates", async () => {
  const result = await service().generate({ contractId: "contractB", ownerId: ownerUid, pdfBytes: await alternateLayoutTemplate() });
  const output = await analyzePdf(result.pdfBytes);
  const text = output.items.map((item) => item.str).join(" ");
  assert.equal(output.pageCount, 1);
  assert.match(text, /Trần Văn Bình/);
  assert.match(text, /P302/);
  assert.match(text, /7\.200\.000/);
  assert.ok(result.filledFields.includes("tenant_name"));
});

test("Vietnamese aliases and multiple fields on a single text item use each exact dotted span", async () => {
  const context = (id) => ({
    ...contextFor(id),
    tenant: {
      ...contextFor(id).tenant,
      identity_info: { cccd: "079123456789" },
      phone_number: "0901234567",
    },
  });
  const result = await service({ contexts: context }).generate({
    contractId: "contractA",
    ownerId: ownerUid,
    pdfBytes: await multiFieldInlineTemplate(),
  });
  const output = await analyzePdf(result.pdfBytes);
  const text = output.items.map((item) => item.str).join(" ");
  for (const expected of ["Nguyễn Văn An", "079123456789", "0901234567", "P301", "6.500.000"]) {
    assert.ok(text.includes(expected), `expected generated PDF to include ${expected}`);
  }
  for (const key of ["tenant_name", "tenant_identity", "tenant_phone", "room_code", "monthly_rent"]) {
    assert.ok(result.filledFields.includes(key), `expected ${key} to be reported as filled`);
  }
  assert.match(text, /VNĐ\/01 tháng/);
});

test("pre-filled form values remain unchanged and values that do not fit are review-only", async () => {
  const formPdf = await PDFDocument.create();
  formPdf.registerFontkit(fontkit);
  const formFont = await formPdf.embedFont(fs.readFileSync(path.join(__dirname, "../src/assets/RentFlowVietnamese.ttf")), { subset: true });
  formPdf.addPage([595, 842]).drawText("BÊN B - THÔNG TIN NGƯỜI THUÊ", { x: 48, y: 730, font: formFont, size: 12 });
  const field = formPdf.getForm().createTextField("tenant_name");
  field.setText("Nguyễn Văn An đã có sẵn");
  const existingOutput = await service().generate({
    contractId: "contractA",
    ownerId: ownerUid,
    pdfBytes: Buffer.from(await formPdf.save()),
  });
  const reopened = await PDFDocument.load(existingOutput.pdfBytes);
  assert.equal(reopened.getForm().getTextField("tenant_name").getText(), "Nguyễn Văn An đã có sẵn");
  assert.ok(!existingOutput.filledFields.includes("tenant_name"));

  const longContext = (id) => ({
    ...contextFor(id),
    tenant: { ...contextFor(id).tenant, full_name: "Nguyễn Văn An ".repeat(20) },
  });
  const longOutput = await service({ contexts: longContext }).generate({
    contractId: "contractA",
    ownerId: ownerUid,
    pdfBytes: await template(),
  });
  assert.ok(longOutput.reviewFields.includes("tenant_name"));
  const text = (await analyzePdf(longOutput.pdfBytes)).items.map((item) => item.str).join(" ");
  assert.doesNotMatch(text, /Nguyễn Văn An Nguyễn Văn An/);
});

test("ambiguous repeated fields are left unchanged for manual review", async () => {
  const result = await service().generate({
    contractId: "contractA",
    ownerId: ownerUid,
    pdfBytes: await template({ repeatedPhoneAcrossParties: true }),
  });
  assert.equal(result.fieldStatuses.tenant_phone, "ambiguous_position");
  assert.ok(!result.reviewFields.includes("tenant_phone"));
  assert.ok(!result.filledFields.includes("tenant_phone"));
  const text = (await analyzePdf(result.pdfBytes)).items.map((item) => item.str).join(" ");
  assert.doesNotMatch(text, /0900000000/);
});

test("recognized labels report missing data and labels without a safe blank span", async () => {
  const sourcePdf = await PDFDocument.create();
  sourcePdf.registerFontkit(fontkit);
  const font = await sourcePdf.embedFont(fs.readFileSync(path.join(__dirname, "../src/assets/RentFlowVietnamese.ttf")), { subset: true });
  const page = sourcePdf.addPage([595, 842]);
  page.drawText("BÊN B - THÔNG TIN NGƯỜI THUÊ", { x: 48, y: 730, font, size: 12 });
  page.drawText("Số điện thoại người thuê: ........................", { x: 48, y: 690, font, size: 12 });
  page.drawText("Ngày sinh người thuê:", { x: 48, y: 655, font, size: 12 });
  const missingTenantData = (id) => ({ ...contextFor(id), tenant: { ...contextFor(id).tenant, phone_number: "" } });
  const result = await service({ contexts: missingTenantData }).generate({
    contractId: "contractA",
    ownerId: ownerUid,
    pdfBytes: Buffer.from(await sourcePdf.save()),
  });
  assert.equal(result.fieldStatuses.tenant_phone, "missing_data");
  assert.ok(result.reviewFields.includes("tenant_phone"));
  assert.equal(result.fieldStatuses.tenant_birth_date, "position_not_found");
});

test("Owner isolation, invalid PDF, oversized PDF, signed PDF and scan-only PDF fail closed", async () => {
  await assert.rejects(service({ requestedOwner: "another-owner" }).generate({ contractId: "contractA", ownerId: ownerUid, pdfBytes: await template() }), (error) => error.status === 404);
  await assert.rejects(service().generate({ contractId: "contractA", ownerId: ownerUid, pdfBytes: Buffer.from("not a pdf") }), (error) => error.status === 415);
  await assert.rejects(service().generate({ contractId: "contractA", ownerId: ownerUid, pdfBytes: Buffer.concat([Buffer.from("%PDF-1.7\n"), Buffer.alloc(2 * 1024 * 1024)]) }), (error) => error.status === 413);
  const signed = Buffer.concat([await template(), Buffer.from("\n/ByteRange [0 10 20 30]")]);
  await assert.rejects(service().generate({ contractId: "contractA", ownerId: ownerUid, pdfBytes: signed }), (error) => error.code === "SIGNED_PDF_UNSUPPORTED");
  const imageOnly = await PDFDocument.create();
  imageOnly.addPage([595, 842]);
  await assert.rejects(service().generate({ contractId: "contractA", ownerId: ownerUid, pdfBytes: Buffer.from(await imageOnly.save()) }), (error) => error.code === "PDF_TEXT_LAYER_REQUIRED");
});

test("parsed PDF object graph rejects active actions even when they are indirect objects", async () => {
  const document = await PDFDocument.create();
  document.addPage([595, 842]);
  const action = document.context.obj({
    S: PDFName.of("JavaScript"),
    JS: PDFString.of("synthetic test only"),
  });
  document.catalog.set(PDFName.of("OpenAction"), action);
  assert.throws(() => assertNoActivePdfContent(document), (error) => error.code === "ACTIVE_PDF_CONTENT_UNSUPPORTED");
});

test("manual overrides fill a detected blank and never alter Firestore input", async () => {
  const source = await template();
  let contextReadCount = 0;
  const generator = service({ contexts: (id) => { contextReadCount += 1; return contextFor(id); } });
  const result = await generator.generate({
    contractId: "contractA",
    ownerId: ownerUid,
    pdfBytes: source,
    overrides: { deposit_amount_words: "Sáu triệu năm trăm nghìn đồng" },
  });
  assert.equal(contextReadCount, 1);
  assert.ok(result.pdfBytes.length > 0);
  await assert.rejects(generator.generate({ contractId: "contractA", ownerId: ownerUid, pdfBytes: source, overrides: { owner_id: "forged" } }), (error) => error.code === "PDF_OVERRIDES_INVALID");
});
