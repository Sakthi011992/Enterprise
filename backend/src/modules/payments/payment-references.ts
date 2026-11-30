/** Reference on the CASH payment line that applies a bar tab's cash deposit (already taken when the tab opened). */
export const TAB_DEPOSIT_REFERENCE = 'TAB_DEPOSIT';

/**
 * Reference on the payment line (in the method the deposit was taken with: CASH, UPI or CARD) that applies a
 * reservation's deposit (already taken at booking). Never opens the drawer; day close counts it as its own method.
 */
export const RESERVATION_DEPOSIT_REFERENCE = 'RESERVATION_DEPOSIT';
