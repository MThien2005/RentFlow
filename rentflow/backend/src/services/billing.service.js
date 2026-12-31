class BillingService {
  constructor(repository) { this.repository = repository; }

  recordCashPayment(invoiceId, businessUser, input) {
    assertOwner(businessUser);
    assertId(invoiceId, "invoiceId");
    const paymentId = input?.paymentId;
    assertId(paymentId, "paymentId");
    if (!Number.isSafeInteger(input?.amount) || input.amount <= 0 || input.amount > 1_000_000_000_000) {
      throw invalid("PAYMENT_AMOUNT_INVALID", "Số tiền thanh toán không hợp lệ.");
    }
    if (typeof input.note !== "string" || input.note.length > 300) {
      throw invalid("PAYMENT_NOTE_INVALID", "Ghi chú thanh toán không hợp lệ.");
    }
    if (typeof input.paidAt !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(input.paidAt)) {
      throw invalid("PAYMENT_DATE_INVALID", "Ngày thanh toán không hợp lệ.");
    }
    const paidAt = new Date(`${input.paidAt}T00:00:00.000Z`);
    if (Number.isNaN(paidAt.getTime()) || paidAt.toISOString().slice(0, 10) !== input.paidAt) {
      throw invalid("PAYMENT_DATE_INVALID", "Ngày thanh toán không hợp lệ.");
    }
    if (paidAt.getTime() > Date.now()) throw invalid("PAYMENT_DATE_FUTURE", "Ngày thanh toán không được ở tương lai.");
    return this.repository.recordCashPayment({
      invoiceId, ownerId: businessUser.ownerId, actorUid: businessUser.firebaseUid,
      input: { paymentId, amount: input.amount, paidAt, note: input.note.trim() },
    });
  }

  deleteInvoice(invoiceId, businessUser, input = {}) {
    assertOwner(businessUser);
    assertId(invoiceId, "invoiceId");
    const reason = typeof input.reason === "string" ? input.reason.trim() : "";
    if (reason.length > 500) {
      throw invalid("INVOICE_DELETE_REASON_INVALID", "Lý do xóa hóa đơn tối đa 500 ký tự.");
    }
    return this.repository.deleteInvoice({
      invoiceId, ownerId: businessUser.ownerId, actorUid: businessUser.firebaseUid,
      reason,
    });
  }

  issueInvoice(businessUser, input) {
    if (!businessUser || !["OWNER", "MANAGER"].includes(businessUser.role)) {
      throw forbidden("INVOICE_ROLE_FORBIDDEN", "Tài khoản này không được phát hành hóa đơn.");
    }
    const invoice = input?.invoice;
    const rawLines = input?.details;
    if (!invoice || typeof invoice !== "object" || Array.isArray(invoice) ||
        !Array.isArray(rawLines) || rawLines.length < 1 || rawLines.length > 7) {
      throw invalid("INVOICE_PAYLOAD_INVALID", "Dữ liệu hóa đơn không hợp lệ.");
    }
    for (const key of ["property_id", "room_id", "contract_id", "tenant_id"]) {
      assertId(invoice[key], key);
    }
    if (input.propertyId !== invoice.property_id) {
      throw invalid("INVOICE_PROPERTY_MISMATCH", "Phạm vi nhà trọ không khớp hóa đơn.");
    }
    const period = parsePeriod(invoice.billing_period);
    const dueDate = parseDate(invoice.due_date);
    if (!period || !dueDate || dueDate < period.end || !Number.isSafeInteger(invoice.total_amount) || invoice.total_amount < 0) {
      throw invalid("INVOICE_PERIOD_INVALID", "Kỳ hoặc hạn thanh toán hóa đơn không hợp lệ.");
    }
    const invoiceType = invoice.invoice_type ?? "REGULAR";
    if (!["REGULAR", "FINAL_SETTLEMENT"].includes(invoiceType)) {
      throw invalid("INVOICE_TYPE_INVALID", "Loại hóa đơn không hợp lệ.");
    }
    const invoiceId = input.invoiceId;
    const legacyRegularId = `${invoice.room_id}_${period.year}${String(period.month).padStart(2, "0")}`;
    const contractScopedRegularId = `${legacyRegularId}_${invoice.contract_id}`;
    const expectedSettlementId = `${invoice.room_id}_FINAL_${invoice.contract_id}`;
    const baseId = invoiceType === "REGULAR" ? contractScopedRegularId : expectedSettlementId;
    const validId = invoiceType === "REGULAR"
      ? invoiceId === legacyRegularId || invoiceId === baseId ||
        (invoiceId.startsWith(`${baseId}_r`) && /^[1-9][0-9]*$/.test(invoiceId.slice(`${baseId}_r`.length)))
      : invoiceId === baseId ||
        (invoiceId.startsWith(`${baseId}_r`) && /^[1-9][0-9]*$/.test(invoiceId.slice(`${baseId}_r`.length)));
    if (!validId || invoice.invoice_id !== invoiceId) {
      throw invalid("INVOICE_ID_INVALID", "Mã hóa đơn không khớp phòng và kỳ.");
    }
    const proposed = {
      ownerId: businessUser.ownerId,
      invoiceType, propertyId: invoice.property_id, roomId: invoice.room_id,
      contractId: invoice.contract_id, tenantId: invoice.tenant_id,
      // Account identity is resolved from the authoritative Tenant profile in
      // BillingRepository. Never accept tenant_user_id from the client.
      tenantUserId: null, billingPeriod: invoice.billing_period,
      periodStart: parseDate(invoice.period_start), periodEnd: parseDate(invoice.period_end),
      dueDate, monthlyRent: invoice.monthly_rent_snapshot,
      propertyName: invoice.property_name, roomCode: invoice.room_code,
      tenantName: invoice.tenant_name, rentCalculationMethod: invoice.rent_calculation_method,
      rentDays: invoice.rent_days, rentPeriodDays: invoice.rent_period_days,
      rentStartDate: parseDate(invoice.rent_start_date), rentEndDate: parseDate(invoice.rent_end_date),
      electricityMode: invoice.electricity_billing_mode, waterMode: invoice.water_billing_mode,
      electricityPersonCount: invoice.electricity_person_count,
      waterPersonCount: invoice.water_person_count,
      priorInvoiceId: invoice.final_settlement_prior_invoice_id || null,
      moveOutDate: parseDate(invoice.final_settlement_move_out_date),
      totalAmount: invoice.total_amount,
    };
    const canonicalStart = new Date(Date.UTC(period.year, period.month - 1, 1));
    const canonicalEnd = new Date(Date.UTC(period.year, period.month, 0));
    if (!proposed.periodStart || !proposed.periodEnd || !proposed.rentStartDate || !proposed.rentEndDate ||
        !sameCalendarDay(proposed.periodStart, canonicalStart) || !sameCalendarDay(proposed.periodEnd, canonicalEnd) ||
        !["FULL_MONTH", "ACTUAL_DAYS"].includes(proposed.rentCalculationMethod) ||
        !["BY_KWH", "BY_PERSON", "FIXED_PER_ROOM"].includes(proposed.electricityMode) ||
        !["BY_M3", "BY_PERSON", "FIXED_PER_ROOM"].includes(proposed.waterMode)) {
      throw invalid("INVOICE_SNAPSHOT_INVALID", "Snapshot tiền thuê hoặc điện nước không đầy đủ.");
    }
    if (invoiceType === "FINAL_SETTLEMENT" &&
        (invoice.final_settlement_contract_id !== invoice.contract_id ||
         invoice.final_settlement_tenant_id !== invoice.tenant_id || !proposed.moveOutDate)) {
      throw invalid("SETTLEMENT_SNAPSHOT_INVALID", "Thông tin hóa đơn tất toán không hợp lệ.");
    }
    const lines = rawLines.map((raw, index) => ({
      id: raw?.invoice_detail_id, invoiceDetailId: raw?.invoice_detail_id,
      invoiceId, lineIndex: index, contractId: invoice.contract_id,
      ownerId: businessUser.ownerId,
      propertyId: invoice.property_id, roomId: invoice.room_id,
      tenantId: invoice.tenant_id, tenantUserId: null,
      billingPeriod: invoice.billing_period, feeType: raw?.fee_type,
      description: raw?.description, quantity: raw?.quantity, unitPrice: raw?.unit_price,
      amount: raw?.amount, chargeKind: raw?.charge_kind, serviceId: raw?.service_id,
      appliedServiceId: raw?.applied_service_id, utilityReadingId: raw?.utility_reading_id,
      utilityRateId: raw?.utility_rate_id, utilityPriceSource: raw?.utility_price_source,
      previous_reading: raw?.previous_reading, current_reading: raw?.current_reading,
      unit: raw?.unit, personCount: raw?.person_count,
      utilityType: raw?.utility_type,
      monthly_rent_snapshot: raw?.monthly_rent_snapshot,
      rent_calculation_method: raw?.rent_calculation_method,
      rent_days: raw?.rent_days, rent_period_days: raw?.rent_period_days,
      rent_start_date: parseDate(raw?.rent_start_date), rent_end_date: parseDate(raw?.rent_end_date),
      raw: { ...raw, tenant_user_id: null },
    }));
    if (lines.some((line) => typeof line.id !== "string" || !line.id || line.id.includes("/"))) {
      throw invalid("INVOICE_DETAIL_ID_INVALID", "Mã khoản mục hóa đơn không hợp lệ.");
    }
    return this.repository.issueInvoice({ ownerId: businessUser.ownerId,
      actorUid: businessUser.firebaseUid, role: businessUser.role,
      invoiceId, proposed, lines });
  }
}

function assertOwner(user) {
  if (!user || user.role !== "OWNER" || user.ownerId !== user.firebaseUid) {
    throw forbidden("OWNER_REQUIRED", "Chỉ Owner sở hữu hóa đơn mới được thực hiện thao tác này.");
  }
}
function assertId(value, label) {
  if (typeof value !== "string" || !value || value.length > 1500 || value.includes("/")) {
    throw invalid("IDENTIFIER_INVALID", `${label} không hợp lệ.`);
  }
}
function invalid(code, message) { const error = new Error(message); error.code = code; error.status = 400; return error; }
function forbidden(code, message) { const error = new Error(message); error.code = code; error.status = 403; return error; }
function parseDate(value) {
  if (typeof value !== "string") return null;
  const date = new Date(value);
  return Number.isFinite(date.getTime()) ? date : null;
}
function parsePeriod(value) {
  if (typeof value !== "string" || !/^(0[1-9]|1[0-2])\/\d{4}$/.test(value)) return null;
  const [month, year] = value.split("/").map(Number);
  return { month, year, end: new Date(Date.UTC(year, month, 0, 23, 59, 59, 999)) };
}
function sameCalendarDay(a, b) {
  return a instanceof Date && b instanceof Date && a.getUTCFullYear() === b.getUTCFullYear() &&
    a.getUTCMonth() === b.getUTCMonth() && a.getUTCDate() === b.getUTCDate();
}

module.exports = { BillingService };
