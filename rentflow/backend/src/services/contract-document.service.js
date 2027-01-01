const fs = require("node:fs");
const path = require("node:path");
const { PDFDocument, PDFArray, PDFDict, PDFName, PDFRef, rgb } = require("pdf-lib");
const fontkit = require("@pdf-lib/fontkit");
// pdfjs-dist 6 needs these Node polyfills while its legacy module loads. A
// static require also makes Vercel's file tracer include the optional native
// platform package, which its internal dynamic require otherwise misses.
const canvasPolyfills = require("@napi-rs/canvas");
globalThis.DOMMatrix ||= canvasPolyfills.DOMMatrix;
globalThis.ImageData ||= canvasPolyfills.ImageData;
globalThis.Path2D ||= canvasPolyfills.Path2D;

const MAX_BYTES = 2 * 1024 * 1024;
const MAX_PAGES = 20;
const FIELD_ALIASES = Object.freeze({
  tenant_name: ["họ và tên người thuê", "họ tên người thuê", "họ và tên", "họ tên", "ông (bà)", "ông/bà", "tên người thuê"],
  tenant_identity: ["cccd/cmnd số", "số căn cước công dân", "số căn cước", "số chứng minh nhân dân", "số cccd", "cccd/cmnd", "số cmnd", "căn cước công dân", "chứng minh nhân dân", "cccd", "cmnd"],
  tenant_phone: ["số điện thoại người thuê", "điện thoại người thuê", "điện thoại liên hệ bên thuê", "điện thoại liên hệ", "số điện thoại", "điện thoại"],
  tenant_email: ["email người thuê", "email bên thuê", "email"],
  tenant_birth_date: ["ngày sinh người thuê", "ngày sinh"],
  tenant_permanent_address: ["địa chỉ thường trú", "hộ khẩu thường trú"],
  tenant_current_address: ["chỗ ở hiện tại", "địa chỉ hiện tại"],
  property_name: ["tên nhà trọ", "tên nhà"],
  property_address: ["địa chỉ nhà cho thuê", "địa chỉ nhà trọ", "địa chỉ nhà"],
  room_code: ["cho thuê phòng", "số phòng", "mã phòng", "phòng thuê"],
  room_floor: ["tầng"],
  room_area: ["diện tích phòng", "diện tích"],
  room_equipment: ["trang thiết bị", "thiết bị trong phòng"],
  monthly_rent: ["giá thuê hàng tháng", "tiền thuê hàng tháng", "giá thuê 01 tháng", "giá thuê một tháng", "tiền thuê một tháng", "giá thuê", "tiền thuê"],
  deposit_amount: ["tiền đặt cọc", "tiền cọc"],
  deposit_amount_words: ["tiền cọc bằng chữ", "số tiền đặt cọc bằng chữ"],
  start_date: ["ngày bắt đầu thuê", "ngày bắt đầu", "ngày vào ở"],
  end_date: ["ngày kết thúc thuê", "ngày kết thúc", "ngày hết hạn"],
  signed_at: ["ngày ký hợp đồng", "ngày ký"],
  occupant_count: ["số lượng người ở", "số người ở", "số người thuê", "số thành viên", "số người"],
  rental_purpose: ["mục đích thuê", "mục đích sử dụng"],
  payment_day: ["ngày thanh toán hàng tháng", "ngày thanh toán", "thanh toán vào ngày"],
  electricity_rate: ["đơn giá phí điện", "đơn giá tiền điện", "đơn giá điện", "giá điện"],
  water_rate: ["đơn giá tiền nước", "đơn giá nước", "giá nước"],
  initial_electricity_reading: ["chỉ số điện bắt đầu hợp đồng", "chỉ số điện ban đầu", "chỉ số điện bắt đầu", "chỉ số điện"],
  initial_water_reading: ["chỉ số nước bắt đầu hợp đồng", "chỉ số nước ban đầu", "chỉ số nước bắt đầu", "chỉ số nước"],
  service_fee: ["phí dịch vụ", "đơn giá dịch vụ"],
});

class ContractDocumentService {
  constructor(repository, { fontBytes } = {}) {
    this.repository = repository;
    this.fontBytes = fontBytes || fs.readFileSync(path.join(__dirname, "../assets/RentFlowVietnamese.ttf"));
  }

  async generate({ contractId, ownerId, pdfBytes, overrides = {} }) {
    if (!Buffer.isBuffer(pdfBytes) || pdfBytes.length < 8 || pdfBytes.length > MAX_BYTES) {
      throw documentError(413, "PDF_SIZE_INVALID", "PDF phải có dung lượng tối đa 2 MB.");
    }
    if (!pdfBytes.subarray(0, 1024).includes(Buffer.from("%PDF-"))) {
      throw documentError(415, "PDF_SIGNATURE_INVALID", "Tệp không có cấu trúc PDF hợp lệ.");
    }
    const raw = pdfBytes.toString("latin1");
    if (/\/ByteRange\s*\[|\/Type\s*\/Sig\b/.test(raw)) {
      throw documentError(422, "SIGNED_PDF_UNSUPPORTED", "Mẫu có chữ ký số; không thể sửa mà vẫn bảo toàn hiệu lực chữ ký.");
    }
    if (/\/JavaScript\b|\/OpenAction\b|\/AA\b|\/Launch\b|\/EmbeddedFiles\b|\/RichMedia\b/.test(raw)) {
      throw documentError(422, "ACTIVE_PDF_CONTENT_UNSUPPORTED", "Mẫu PDF chứa hành động hoặc tệp đính kèm không được hỗ trợ.");
    }

    const context = await this.repository.getOwnerContractContext(contractId, ownerId);
    const values = contractValues(context);
    applyOverrides(values, overrides);
    const analysis = await analyzePdf(pdfBytes);
    if (analysis.pageCount > MAX_PAGES) {
      throw documentError(413, "PDF_PAGE_LIMIT", `Mẫu PDF vượt giới hạn ${MAX_PAGES} trang.`);
    }
    if (analysis.textItems === 0) {
      throw documentError(422, "PDF_TEXT_LAYER_REQUIRED", "Mẫu không có lớp văn bản. Phiên bản này chưa hỗ trợ PDF scan/OCR.");
    }

    let output;
    const filled = new Set();
    const review = new Set();
    const fieldStatuses = new Map();
    try {
      const document = await PDFDocument.load(pdfBytes, { updateMetadata: false, throwOnInvalidObject: true });
      if (document.getPages().length !== analysis.pageCount) throw invalidPdf();
      assertNoActivePdfContent(document);
      document.registerFontkit(fontkit);
      const font = await document.embedFont(this.fontBytes, { subset: true });
      const pages = document.getPages();
      fillAcroForm(document, values, font, filled, review, fieldStatuses);
      const placeholders = detectPlaceholders(analysis.items);
      const candidateGroups = new Map();
      for (const entry of placeholders) candidateGroups.set(entry.match.key, [...(candidateGroups.get(entry.match.key) || []), entry]);
      for (const { item, match } of placeholders) {
        const group = candidateGroups.get(match.key);
        const repeatedSameSection = group.length > 1 && group[0].item.section !== "unknown" && group.every((candidate) => candidate.item.section === group[0].item.section);
        const repeatedTenantFields = match.key.startsWith("tenant_") && repeatedSameSection && group[0].item.section === "tenant";
        if ((group.length !== 1 && !repeatedSameSection) ||
            (match.key.startsWith("tenant_") && item.section === "owner") ||
            (match.key.startsWith("tenant_") && !match.explicitTenant && item.section !== "tenant")) {
          fieldStatuses.set(match.key, "ambiguous_position");
          continue;
        }
        const value = values[match.key];
        if (!value) {
          review.add(match.key);
          fieldStatuses.set(match.key, "missing_data");
          continue;
        }
        const page = pages[item.pageIndex];
        const fontSize = Math.max(7, Math.min(14, Math.abs(item.transform[3]) || 10));
        // PDF.js reports the source text baseline in transform[5]; use it
        // directly so the added text aligns with the contract line.
        const y = item.transform[5];
        const prefix = item.str.slice(0, match.startOffset);
        const throughMarker = item.str.slice(0, match.endOffset);
        // PDF.js reports the width of a text run, not individual glyphs. Use
        // both the proportional source width and our Vietnamese font's label
        // width, choosing the farther-right boundary to avoid painting over a
        // label when the source font has wider glyphs.
        const sourceWidth = Number.isFinite(item.width) ? item.width : 0;
        const measuredRunWidth = font.widthOfTextAtSize(item.str, fontSize);
        const sourceOffset = (text) => measuredRunWidth > 0
          ? sourceWidth * font.widthOfTextAtSize(text, fontSize) / measuredRunWidth
          : sourceWidth * text.length / Math.max(1, item.str.length);
        const xOffset = sourceOffset(prefix);
        const endOffset = sourceOffset(throughMarker);
        const x = item.transform[4] + xOffset + 0.25;
        const fieldWidth = Math.max(0, endOffset - xOffset - 0.25);
        const textWidth = font.widthOfTextAtSize(value, fontSize);
        if (fieldWidth < 4 || textWidth > fieldWidth) {
          review.add(match.key);
          fieldStatuses.set(match.key, "insufficient_space");
          continue;
        }
        // Cover only a detected dotted/underscored blank span. Existing text is
        // never replaced; data that cannot fit is left for the Owner to review.
        page.drawRectangle({ x, y: y - fontSize * 0.18, width: fieldWidth, height: fontSize * 1.06, color: rgb(1, 1, 1) });
        page.drawText(value, { x, y, size: fontSize, font, maxWidth: fieldWidth, lineHeight: fontSize * 1.15 });
        filled.add(match.key);
        fieldStatuses.set(match.key, "filled");
      }
      if (document.getForm().getFields().some((field) => field.constructor.name.toLowerCase().includes("signature"))) {
        throw documentError(422, "SIGNED_PDF_UNSUPPORTED", "Mẫu chứa trường chữ ký; RentFlow không sửa tài liệu có chữ ký.");
      }
      document.getForm().updateFieldAppearances(font);
      output = Buffer.from(await document.save({ useObjectStreams: true, addDefaultPage: false }));
    } catch (error) {
      if (error.status) throw error;
      throw invalidPdf();
    }
    if (output.length > MAX_BYTES) throw documentError(413, "PDF_OUTPUT_TOO_LARGE", "PDF sau khi điền vượt giới hạn tải xuống 2 MB.");
    const labeledKeys = new Set();
    for (const item of analysis.items) {
      const labels = fieldLabelMatches(item.str);
      for (const label of labels) {
        labeledKeys.add(label.key);
        if (fieldStatuses.has(label.key)) continue;
        const nextLabel = labels
          .filter((candidate) => candidate.originalStart > label.originalEnd)
          .sort((left, right) => left.originalStart - right.originalStart)[0];
        const tail = item.str.slice(label.originalEnd, nextLabel?.originalStart ?? item.str.length)
          .replace(/^\s*[:：]?\s*/u, "")
          .replace(/[;；,，\s]+$/u, "");
        if (tail && !/^[._…\-–—\s]+$/u.test(tail)) {
          fieldStatuses.set(label.key, "existing_content_preserved");
        }
      }
    }
    for (const key of labeledKeys) {
      if (!fieldStatuses.has(key)) fieldStatuses.set(key, "position_not_found");
    }
    return {
      pdfBytes: output,
      pageCount: analysis.pageCount,
      filledFields: [...filled],
      reviewFields: [...review],
      fieldStatuses: Object.fromEntries(fieldStatuses),
    };
  }
}

async function analyzePdf(bytes) {
  let pdf;
  let loadingTask;
  let analysisStage = "pdfjs_import";
  const standardFontDataUrl = `${path.join(__dirname, "../assets/pdfjs-standard-fonts")}${path.sep}`;
  try {
    const { getDocument } = await import("pdfjs-dist/legacy/build/pdf.mjs");
    // In a Vercel serverless bundle PDF.js's default relative worker URL may
    // point outside the traced function output. Register the worker module
    // explicitly so PDF.js uses its supported in-process worker path. This
    // also avoids spawning a worker thread for each generated document.
    globalThis.pdfjsWorker ||= await import("pdfjs-dist/legacy/build/pdf.worker.mjs");
    // Keep PDF.js's standard font data beside this service. Vercel's legacy
    // @vercel/node builder cannot use the modern `functions.includeFiles`
    // setting alongside `builds`; the local copy is reliably traced with the
    // other service assets and prevents standard-font PDFs failing in Staging.
    analysisStage = "pdfjs_load";
    loadingTask = getDocument({ data: new Uint8Array(bytes), standardFontDataUrl, useSystemFonts: false, isEvalSupported: false, stopAtErrors: true });
    pdf = await loadingTask.promise;
    analysisStage = "page_count";
    const pageCount = pdf.numPages;
    if (pageCount > MAX_PAGES) return { pageCount, items: [], textItems: 0 };
    const items = [];
    for (let pageIndex = 0; pageIndex < pageCount; pageIndex += 1) {
      analysisStage = `page_${pageIndex + 1}_text`;
      const page = await pdf.getPage(pageIndex + 1);
      const content = await page.getTextContent({ includeMarkedContent: false });
      let section = "unknown";
      for (const item of content.items) {
        if (typeof item.str === "string" && Array.isArray(item.transform)) {
          const normalized = normalize(item.str);
          if (/\bben\s*(a|cho thue)\b/u.test(normalized)) section = "owner";
          if (/\bben\s*(b|thue)\b/u.test(normalized)) section = "tenant";
          items.push({ pageIndex, str: item.str, transform: item.transform, width: item.width, height: item.height, section });
        }
      }
      page.cleanup();
    }
    return { pageCount, items, textItems: items.filter((item) => item.str.trim()).length };
  } catch (error) {
    process.stderr.write(`${JSON.stringify({
      severity: "WARNING",
      event: "contract_pdf_analysis_rejected",
      analysisStage,
      parserError: typeof error?.name === "string" ? error.name.slice(0, 80) : "unknown",
      parserCode: typeof error?.code === "string" ? error.code.slice(0, 80) : undefined,
      standardFontAssetsPresent: fs.existsSync(standardFontDataUrl),
    })}\n`);
    if (error.name === "PasswordException") throw documentError(422, "PDF_ENCRYPTED", "PDF được mã hóa hoặc yêu cầu mật khẩu.");
    throw invalidPdf();
  } finally {
    if (loadingTask && typeof loadingTask.destroy === "function") await loadingTask.destroy();
  }
}

function fillAcroForm(document, values, font, filled, review, fieldStatuses) {
  const form = document.getForm();
  const candidates = form.getFields().map((field) => ({ field, key: identifyField(field.getName()) })).filter((item) => item.key);
  const counts = new Map();
  for (const item of candidates) counts.set(item.key, (counts.get(item.key) || 0) + 1);
  for (const { field, key } of candidates) {
    if (typeof field.getText !== "function" || typeof field.setText !== "function") continue;
    if (counts.get(key) !== 1) {
      fieldStatuses.set(key, "ambiguous_position");
      continue;
    }
    if (field.getText().trim()) {
      fieldStatuses.set(key, "existing_content_preserved");
      continue;
    }
    const value = values[key];
    if (!value) {
      review.add(key);
      fieldStatuses.set(key, "missing_data");
      continue;
    }
    field.setText(value);
    filled.add(key);
    fieldStatuses.set(key, "filled");
  }
}

function assertNoActivePdfContent(document) {
  const dangerousKeys = new Set([
    "/OpenAction", "/AA", "/JavaScript", "/JS", "/Launch",
    "/EmbeddedFiles", "/RichMedia", "/EF",
  ]);
  const dangerousActions = new Set([
    "/JavaScript", "/Launch", "/GoToR", "/SubmitForm", "/ImportData",
    "/Rendition", "/RichMediaExecute",
  ]);
  const pending = [document.catalog.dict];
  for (const [, object] of document.context.enumerateIndirectObjects()) pending.push(object);
  const seen = new Set();
  let visited = 0;
  while (pending.length) {
    const item = pending.pop();
    if (!item || seen.has(item)) continue;
    seen.add(item);
    if (++visited > 50_000) {
      throw documentError(422, "PDF_OBJECT_LIMIT", "PDF có cấu trúc quá phức tạp để xử lý an toàn.");
    }
    if (item instanceof PDFRef) {
      pending.push(document.context.lookup(item));
      continue;
    }
    if (item instanceof PDFArray) {
      for (let index = 0; index < item.size(); index += 1) pending.push(item.get(index));
      continue;
    }
    if (!(item instanceof PDFDict)) continue;
    let actionType = "";
    for (const [key, value] of item.entries()) {
      const keyName = key.toString();
      if (dangerousKeys.has(keyName)) {
        throw documentError(422, "ACTIVE_PDF_CONTENT_UNSUPPORTED", "Mẫu PDF chứa hành động hoặc tệp đính kèm không được hỗ trợ.");
      }
      if (keyName === "/S" && value instanceof PDFName) actionType = value.toString();
      pending.push(value);
    }
    if (dangerousActions.has(actionType)) {
      throw documentError(422, "ACTIVE_PDF_CONTENT_UNSUPPORTED", "Mẫu PDF chứa hành động không được hỗ trợ.");
    }
  }
}

function findPlaceholder(text) {
  return inlinePlaceholderMatches(text)[0] || null;
}

function detectPlaceholders(items) {
  const candidates = [];
  const consumed = new Set();
  for (let index = 0; index < items.length; index += 1) {
    const label = items[index];
    const direct = inlinePlaceholderMatches(label.str);
    if (direct.length > 0) {
      for (const match of direct) candidates.push({ item: label, match });
      consumed.add(index);
      continue;
    }
    const labels = fieldLabelMatches(label.str);
    if (labels.length === 0) continue;
    for (const labelMatch of labels) {
      let nearest = -1;
      let nearestDistance = Infinity;
      const labelRight = label.transform[4] + label.width;
      for (let next = 0; next < items.length; next += 1) {
        const blank = items[next];
        if (next === index || consumed.has(next) || blank.pageIndex !== label.pageIndex ||
            Math.abs(blank.transform[5] - label.transform[5]) > Math.max(3, Math.abs(label.height) * 0.4) ||
            blank.transform[4] < labelRight - 1 ||
            !/^[\s._…\-–—]+$/u.test(blank.str) || !/[._…\-–—]{3,}/u.test(blank.str)) continue;
        const right = blank.transform[4];
        const anotherLabelBetween = items.some((other, otherIndex) => otherIndex !== index && otherIndex !== next &&
          other.pageIndex === label.pageIndex &&
          Math.abs(other.transform[5] - label.transform[5]) <= Math.max(3, Math.abs(label.height) * 0.4) &&
          other.transform[4] >= labelRight && other.transform[4] < right &&
          fieldLabelMatches(other.str).length > 0);
        if (anotherLabelBetween) continue;
        const distance = right - labelRight;
        if (distance < nearestDistance) { nearest = next; nearestDistance = distance; }
      }
      if (nearest >= 0) {
        const blank = items[nearest];
        candidates.push({
          item: blank,
          match: {
            key: labelMatch.key,
            startOffset: 0,
            endOffset: blank.str.length,
            explicitTenant: labelMatch.explicitTenant,
          },
        });
        consumed.add(nearest);
      }
    }
  }
  return deduplicateCandidates(candidates);
}

function findFieldLabel(text) {
  return fieldLabelMatches(text)[0]?.key || null;
}

function inlinePlaceholderMatches(text) {
  const mapping = normalizedOffsets(text);
  const labels = collectLabelMatches(text, mapping);
  const matches = [];
  for (const label of labels) {
    const tail = text.slice(label.originalEnd);
    const marker = tail.match(/^(\s*[:：]?\s*)([._…\-–—]{3,})/u);
    if (!marker) continue;
    const startOffset = label.originalEnd + marker[1].length;
    matches.push({
      key: label.key,
      startOffset,
      endOffset: startOffset + marker[2].length,
      explicitTenant: label.explicitTenant,
      prefixLength: startOffset,
      directPlaceholder: true,
    });
  }
  return deduplicateMatches(matches);
}

function fieldLabelMatches(text) {
  return deduplicateMatches(collectLabelMatches(text, normalizedOffsets(text)));
}

function collectLabelMatches(text, mapping) {
  const matches = [];
  for (const [key, aliases] of Object.entries(FIELD_ALIASES)) {
    const orderedAliases = [...aliases].sort((left, right) => normalize(right).length - normalize(left).length);
    for (const alias of orderedAliases) {
      const needle = normalize(alias);
      if (!needle) continue;
      let from = 0;
      while (from <= mapping.normalized.length - needle.length) {
        const index = mapping.normalized.indexOf(needle, from);
        if (index < 0) break;
        const before = index === 0 ? "" : mapping.normalized[index - 1];
        const after = mapping.normalized[index + needle.length] || "";
        const wordAlias = /^[\p{L}\p{N}]/u.test(needle[0]) && /[\p{L}\p{N}]$/u.test(needle);
        if (!wordAlias || (!/[\p{L}\p{N}]/u.test(before) && !/[\p{L}\p{N}]/u.test(after))) {
          const originalStart = mapping.starts[index];
          const originalEnd = mapping.ends[index + needle.length - 1];
          const normalizedWhole = mapping.normalized;
          const explicitTenant = /\b(?:nguoi thue|ben b|ben thue)\b/u.test(normalizedWhole) ||
            key.startsWith("tenant_") && /cccd|cmnd|can cuoc|dien thoai/u.test(needle);
          matches.push({ key, alias, originalStart, originalEnd, explicitTenant });
        }
        from = index + Math.max(needle.length, 1);
      }
    }
  }
  return matches;
}

function normalizedOffsets(text) {
  let normalized = "";
  const starts = [];
  const ends = [];
  let offset = 0;
  let pendingSpace = null;
  for (const char of text) {
    const charStart = offset;
    offset += char.length;
    const folded = char.normalize("NFD").replace(/\p{M}/gu, "").replace(/đ/giu, "d").toLowerCase();
    if (/\s/u.test(folded)) {
      if (normalized.length > 0 && pendingSpace == null) pendingSpace = { start: charStart, end: offset };
      else if (pendingSpace != null) pendingSpace.end = offset;
      continue;
    }
    if (pendingSpace != null) {
      normalized += " ";
      starts.push(pendingSpace.start);
      ends.push(pendingSpace.end);
      pendingSpace = null;
    }
    for (const foldedChar of folded) {
      normalized += foldedChar;
      starts.push(charStart);
      ends.push(offset);
    }
  }
  return { normalized: normalized.trimEnd(), starts, ends };
}

function deduplicateMatches(matches) {
  const sorted = [...matches].sort((left, right) =>
    (left.originalStart ?? left.startOffset) - (right.originalStart ?? right.startOffset) ||
    (right.alias?.length || (right.endOffset - right.startOffset)) - (left.alias?.length || (left.endOffset - left.startOffset)));
  const output = [];
  for (const match of sorted) {
    const start = match.originalStart ?? match.startOffset;
    const end = match.originalEnd ?? match.endOffset;
    if (output.some((item) => {
      const otherStart = item.originalStart ?? item.startOffset;
      const otherEnd = item.originalEnd ?? item.endOffset;
      return start < otherEnd && end > otherStart;
    })) continue;
    output.push(match);
  }
  return output;
}

function deduplicateCandidates(candidates) {
  const output = [];
  for (const candidate of candidates) {
    const duplicate = output.some((other) => other.item.pageIndex === candidate.item.pageIndex &&
      Math.abs(other.item.transform[5] - candidate.item.transform[5]) < 0.5 &&
      other.match.key === candidate.match.key &&
      Math.abs(other.match.startOffset - candidate.match.startOffset) < 0.5);
    if (!duplicate) output.push(candidate);
  }
  return output;
}

function identifyField(name) {
  const normalized = normalize(name).replace(/[_-]+/g, " ");
  for (const [key, aliases] of Object.entries(FIELD_ALIASES)) {
    if (normalized === normalize(key).replace(/_/g, " ") || aliases.some((alias) => normalized === normalize(alias))) return key;
  }
  return null;
}

function contractValues({ contract, property, room, tenant }) {
  const pick = (...values) => values.find((value) => typeof value === "string" && value.trim()) || "";
  const identity = tenant.identity_info && typeof tenant.identity_info === "object" ? tenant.identity_info : {};
  const date = (value) => {
    const result = value?.toDate ? value.toDate() : value instanceof Date ? value : null;
    return result ? `${String(result.getDate()).padStart(2, "0")}/${String(result.getMonth() + 1).padStart(2, "0")}/${result.getFullYear()}` : "";
  };
  const money = (value) => Number.isSafeInteger(value) && value >= 0 ? new Intl.NumberFormat("vi-VN").format(value) : "";
  return {
    tenant_name: pick(tenant.full_name, tenant.name),
    tenant_identity: pick(identity.cccd, tenant.cccd, tenant.cmnd, tenant.identity_number),
    tenant_phone: pick(tenant.phone_number, tenant.phone),
    tenant_email: pick(tenant.email),
    tenant_birth_date: date(identity.date_of_birth || tenant.date_of_birth || tenant.birth_date),
    tenant_permanent_address: pick(identity.permanent_address, tenant.permanent_address, tenant.address),
    tenant_current_address: pick(tenant.current_address),
    property_name: pick(property.property_name, property.name),
    property_address: pick(property.address, property.full_address),
    room_code: pick(room.room_number, room.room_code),
    room_floor: Number.isFinite(room.floor) ? String(room.floor) : "",
    room_area: Number.isFinite(room.area) ? `${room.area} m²` : "",
    room_equipment: Array.isArray(room.equipment) ? room.equipment.filter((item) => typeof item === "string").join(", ") : "",
    monthly_rent: money(contract.monthly_rent),
    deposit_amount: money(contract.deposit_amount),
    deposit_amount_words: "",
    start_date: date(contract.start_date),
    end_date: date(contract.end_date),
    signed_at: date(contract.signed_at || contract.created_at),
    occupant_count: Number.isSafeInteger(contract.occupant_count) ? String(contract.occupant_count) : "",
    rental_purpose: pick(contract.rental_purpose, contract.purpose),
    payment_day: Number.isSafeInteger(contract.payment_day) ? String(contract.payment_day) : "",
    // Rates and services are intentionally left for review unless they are
    // immutable snapshots on this Contract. Current catalog prices are not a
    // safe substitute for historical contract terms.
    electricity_rate: money(contract.electricity_rate_snapshot),
    water_rate: money(contract.water_rate_snapshot),
    initial_electricity_reading: Number.isSafeInteger(contract.initial_electricity_reading) ? String(contract.initial_electricity_reading) : "",
    initial_water_reading: Number.isSafeInteger(contract.initial_water_reading) ? String(contract.initial_water_reading) : "",
    service_fee: money(contract.service_fee_snapshot),
  };
}

function applyOverrides(values, overrides) {
  if (overrides == null) return;
  if (!overrides || typeof overrides !== "object" || Array.isArray(overrides) || Object.keys(overrides).length > 25) {
    throw documentError(400, "PDF_OVERRIDES_INVALID", "Thông tin bổ sung không hợp lệ.");
  }
  for (const [key, value] of Object.entries(overrides)) {
    if (!Object.prototype.hasOwnProperty.call(FIELD_ALIASES, key) || typeof value !== "string" || value.length > 300 || /[\u0000-\u0008\u000b\u000c\u000e-\u001f]/u.test(value)) {
      throw documentError(400, "PDF_OVERRIDES_INVALID", "Thông tin bổ sung không hợp lệ.");
    }
    values[key] = value.trim();
  }
}

function normalize(value) {
  return value.normalize("NFD").replace(/\p{M}/gu, "").replace(/đ/giu, "d").toLowerCase();
}

function invalidPdf() {
  return documentError(422, "PDF_INVALID", "Không đọc được cấu trúc PDF. Hãy chọn một tệp PDF hợp lệ không bị hỏng.");
}

function documentError(status, code, message) {
  return Object.assign(new Error(message), { status, code });
}

module.exports = { ContractDocumentService, FIELD_ALIASES, MAX_BYTES, MAX_PAGES, analyzePdf, assertNoActivePdfContent, contractValues, detectPlaceholders, findFieldLabel, findPlaceholder, identifyField };
