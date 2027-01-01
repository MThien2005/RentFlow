const crypto = require("node:crypto");
const { businessDate } = require("../utils/business-date");

class ContractTerminationError extends Error {
  constructor(code, message, status = 400, blockers) {
    super(message);
    this.name = "ContractTerminationError";
    this.code = code;
    this.status = status;
    this.blockers = blockers;
  }
}

class ContractTerminationService {
  constructor(contractRepository) {
    this.contracts = contractRepository;
  }

  async preview(contractId, ownerId) {
    assertDocumentId(contractId);
    const preview = await this.contracts.getTerminationSnapshot(contractId);
    if (!preview || preview.contract.ownerId !== ownerId) {
      throw new ContractTerminationError("CONTRACT_NOT_FOUND", "Không tìm thấy hợp đồng.", 404);
    }
    return preview;
  }

  async activeRoomRents(propertyId, businessUser) {
    assertDocumentId(propertyId);
    if (!businessUser || !["OWNER", "MANAGER"].includes(businessUser.role)) {
      throw new ContractTerminationError("ROLE_FORBIDDEN", "Tài khoản không có quyền xem giá hợp đồng.", 403);
    }
    if (businessUser.role === "MANAGER" &&
        (!businessUser.manager?.propertyIds?.includes(propertyId) ||
         !businessUser.manager?.permissions?.includes("contracts"))) {
      throw new ContractTerminationError("PERMISSION_FORBIDDEN", "Bạn không có quyền xem hợp đồng của nhà trọ này.", 403);
    }
    const ownerId = businessUser.role === "OWNER"
      ? businessUser.firebaseUid : businessUser.manager.ownerId;
    return this.contracts.getActiveRoomRents(propertyId, ownerId);
  }

  async terminate(contractId, businessUser, input) {
    assertDocumentId(contractId);
    if (!businessUser || businessUser.role !== "OWNER" || businessUser.ownerId !== businessUser.firebaseUid) {
      throw new ContractTerminationError("OWNER_REQUIRED", "Chỉ Owner sở hữu hợp đồng mới được thanh lý.", 403);
    }
    const request = validateRequest(input);
    const requestHash = crypto.createHash("sha256")
      .update(JSON.stringify({ contractId, ...request }))
      .digest("hex");
    return this.contracts.terminate({
      contractId,
      ownerId: businessUser.ownerId,
      actorUid: businessUser.firebaseUid,
      request,
      requestHash,
    });
  }

  async updateTerms(contractId, businessUser, input) {
    assertDocumentId(contractId);
    assertOwner(businessUser);
    const request = validateTermsRequest(input);
    const requestHash = crypto.createHash("sha256")
      .update(JSON.stringify({ contractId, ownerId: businessUser.ownerId, ...request }))
      .digest("hex");
    return this.contracts.updateTerms({
      contractId,
      ownerId: businessUser.ownerId,
      actorUid: businessUser.firebaseUid,
      request,
      requestHash,
    });
  }

  async deletionPreview(contractId, businessUser) {
    assertDocumentId(contractId);
    assertOwner(businessUser);
    const preview = await this.contracts.getDeletionPreview(contractId, businessUser.ownerId);
    preview.contract.id = contractId;
    return preview;
  }

  async deleteOrArchive(contractId, businessUser, input) {
    assertDocumentId(contractId);
    assertOwner(businessUser);
    const reason = validateDeletionReason(input);
    return this.contracts.deleteOrArchive({
      contractId, ownerId: businessUser.ownerId, actorUid: businessUser.firebaseUid, reason,
    });
  }
}

function validateDeletionReason(input) {
  if (!input || typeof input !== "object" || Array.isArray(input) ||
      Object.keys(input).some((key) => key !== "reason")) {
    throw new ContractTerminationError("REQUEST_INVALID", "Nội dung yêu cầu xóa hợp đồng không hợp lệ.");
  }
  return text(input.reason, 2, 500, "Lý do xóa hợp đồng").trim();
}

function validateTermsRequest(input) {
  if (!input || typeof input !== "object" || Array.isArray(input) ||
      Object.keys(input).some((key) => !["endDate", "monthlyRent", "note", "expected"].includes(key))) {
    throw new ContractTerminationError("CONTRACT_TERMS_INVALID", "Thông tin chỉnh sửa hợp đồng không hợp lệ.");
  }
  const expected = input.expected;
  if (!expected || typeof expected !== "object" || Array.isArray(expected) ||
      Object.keys(expected).some((key) => !["endDate", "monthlyRent", "note"].includes(key)) ||
      !["endDate", "monthlyRent", "note"].every((key) => Object.hasOwn(expected, key))) {
    throw new ContractTerminationError("CONTRACT_EXPECTATION_INVALID", "Hợp đồng đã thay đổi. Hãy tải lại trước khi lưu.", 409);
  }
  const endDate = dateOnly(input.endDate, "Ngày kết thúc");
  const expectedEndDate = dateOnly(expected.endDate, "Ngày kết thúc hiện tại");
  const monthlyRent = amount(input.monthlyRent, "Giá thuê");
  const expectedMonthlyRent = amount(expected.monthlyRent, "Giá thuê hiện tại");
  const note = text(input.note, 0, 2000, "Ghi chú").trim();
  const expectedNote = text(expected.note, 0, 2000, "Ghi chú hiện tại").trim();
  if (endDate <= businessDate(new Date())) {
    throw new ContractTerminationError("CONTRACT_END_DATE_INVALID", "Ngày kết thúc mới phải ở tương lai.");
  }
  return { endDate, monthlyRent, note, expectedEndDate, expectedMonthlyRent, expectedNote };
}

function dateOnly(value, label) {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    throw new ContractTerminationError("CONTRACT_DATE_INVALID", `${label} không hợp lệ.`);
  }
  const parsed = new Date(`${value}T00:00:00.000Z`);
  if (Number.isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== value) {
    throw new ContractTerminationError("CONTRACT_DATE_INVALID", `${label} không hợp lệ.`);
  }
  return value;
}

function assertOwner(user) {
  if (!user || user.role !== "OWNER" || user.ownerId !== user.firebaseUid) {
    throw new ContractTerminationError("OWNER_REQUIRED", "Chỉ Owner sở hữu hợp đồng mới được thực hiện thao tác này.", 403);
  }
}

function validateRequest(input) {
  if (!input || typeof input !== "object" || Array.isArray(input)) {
    throw new ContractTerminationError("REQUEST_INVALID", "Nội dung yêu cầu không hợp lệ.");
  }
  const allowed = new Set([
    "moveOutDate", "reason", "note", "depositReceivedAmount",
    "depositDeductionAmount", "depositDeductionReason", "depositRefundConfirmed",
    "settlementNote", "finalInvoiceDecision", "finalInvoiceId",
  ]);
  if (Object.keys(input).some((key) => !allowed.has(key))) {
    throw new ContractTerminationError("REQUEST_FIELDS_INVALID", "Yêu cầu chứa trường không được hỗ trợ.");
  }
  const moveOutDate = input.moveOutDate;
  if (typeof moveOutDate !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(moveOutDate)) {
    throw new ContractTerminationError("MOVE_OUT_DATE_INVALID", "Ngày dọn đi không hợp lệ.");
  }
  const parsedDate = new Date(`${moveOutDate}T00:00:00.000Z`);
  if (Number.isNaN(parsedDate.getTime()) || parsedDate.toISOString().slice(0, 10) !== moveOutDate) {
    throw new ContractTerminationError("MOVE_OUT_DATE_INVALID", "Ngày dọn đi không hợp lệ.");
  }
  const today = new Date();
  const todayUtc = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate()));
  if (parsedDate > todayUtc) {
    throw new ContractTerminationError("MOVE_OUT_DATE_FUTURE", "Ngày dọn đi không được ở tương lai.");
  }
  const reason = text(input.reason, 2, 500, "Lý do thanh lý");
  const note = text(input.note ?? "", 0, 2000, "Ghi chú");
  const deductionReason = text(input.depositDeductionReason ?? "", 0, 500, "Lý do khấu trừ");
  const settlementNote = text(input.settlementNote ?? "", 0, 2000, "Ghi chú quyết toán");
  const received = amount(input.depositReceivedAmount, "Tiền cọc thực nhận");
  const deduction = amount(input.depositDeductionAmount, "Khoản khấu trừ");
  if (deduction > received) {
    throw new ContractTerminationError("DEPOSIT_DEDUCTION_INVALID", "Khoản khấu trừ không được lớn hơn tiền cọc thực nhận.");
  }
  if (deduction > 0 && deductionReason.trim().length < 2) {
    throw new ContractTerminationError("DEDUCTION_REASON_REQUIRED", "Hãy nhập lý do khấu trừ tiền cọc.");
  }
  const refund = received - deduction;
  if (refund > 0 && input.depositRefundConfirmed !== true) {
    throw new ContractTerminationError("REFUND_CONFIRMATION_REQUIRED", "Hãy xác nhận đã hoàn trả tiền cọc thực tế.");
  }
  const decision = input.finalInvoiceDecision;
  if (!["FINAL_INVOICE_ISSUED", "NO_ADDITIONAL_INVOICE"].includes(decision)) {
    throw new ContractTerminationError("FINAL_INVOICE_DECISION_INVALID", "Hãy xác nhận lựa chọn hóa đơn tất toán.");
  }
  const finalInvoiceId = input.finalInvoiceId ?? null;
  if (decision === "FINAL_INVOICE_ISSUED" &&
      (typeof finalInvoiceId !== "string" || !finalInvoiceId || finalInvoiceId.includes("/"))) {
    throw new ContractTerminationError("FINAL_INVOICE_REQUIRED", "Không tìm thấy hóa đơn tất toán đã chọn.");
  }
  if (decision === "NO_ADDITIONAL_INVOICE" && finalInvoiceId !== null) {
    throw new ContractTerminationError("FINAL_INVOICE_DECISION_INVALID", "Lựa chọn không lập hóa đơn không được kèm hóa đơn.");
  }
  return {
    moveOutDate, reason: reason.trim(), note: note.trim(),
    depositReceivedAmount: received,
    depositDeductionAmount: deduction,
    depositDeductionReason: deductionReason.trim(),
    depositRefundConfirmed: input.depositRefundConfirmed === true,
    settlementNote: settlementNote.trim(),
    finalInvoiceDecision: decision,
    finalInvoiceId,
  };
}

function amount(value, label) {
  if (!Number.isSafeInteger(value) || value < 0 || value > 1_000_000_000_000) {
    throw new ContractTerminationError("AMOUNT_INVALID", `${label} không hợp lệ.`);
  }
  return value;
}
function text(value, min, max, label) {
  if (typeof value !== "string" || value.trim().length < min || value.length > max) {
    throw new ContractTerminationError("TEXT_INVALID", `${label} không hợp lệ.`);
  }
  return value;
}
function assertDocumentId(value) {
  if (typeof value !== "string" || !value || value.includes("/") || value.length > 1500) {
    throw new ContractTerminationError("CONTRACT_ID_INVALID", "Mã hợp đồng không hợp lệ.");
  }
}

module.exports = { ContractTerminationService, ContractTerminationError, validateRequest, validateDeletionReason };
