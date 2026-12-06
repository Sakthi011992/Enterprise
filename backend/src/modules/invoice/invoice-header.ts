/** The seller block of an invoice (PLAN 2.4): the outlet's legal entity, its GSTIN and address. */
export interface InvoiceHeader {
  /** The outlet's legal name; the business (tenant) name when the outlet has none. */
  legalName: string;
  gstin: string | null;
  outletName: string | null;
  address: string | null;
  stateCode: string | null;
}

export function resolveInvoiceHeader(
  tenantName: string,
  outlet: { name: string; address: string | null; legalName: string | null; gstin: string | null; stateCode: string | null } | null,
): InvoiceHeader {
  const legalName = outlet?.legalName?.trim();
  return {
    legalName: legalName ? legalName : tenantName,
    gstin: outlet?.gstin ?? null,
    outletName: outlet?.name ?? null,
    address: outlet?.address ?? null,
    stateCode: outlet?.stateCode ?? null,
  };
}
