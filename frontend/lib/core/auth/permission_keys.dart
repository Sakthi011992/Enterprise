/// Permission keys mirrored from the backend catalog (PLAN 1.1).
/// The backend is the source of truth; these constants only name keys.
abstract class Perm {
  static const salesOrdersTake = 'sales.orders.take';
  static const salesPaymentsTake = 'sales.payments.take';
  static const salesDiscountGive = 'sales.discount.give';
  static const salesVoid = 'sales.void';
  static const salesTabOpen = 'sales.tab.open';
  static const kdsBump = 'kds.bump';
  static const menuEdit = 'menu.edit';
  static const menuMark86 = 'menu.mark86';
  static const stockCount = 'stock.count';
  static const stockPurchaseOrders = 'stock.purchaseOrders';
  static const guestsQueue = 'guests.queue';
  static const guestsOrdersConfirm = 'guests.orders.confirm';
  static const crmCustomers = 'crm.customers';
  static const crmLoyalty = 'crm.loyalty';
  static const reservations = 'reservations';
  static const accountingView = 'accounting.view';
  static const accountingExpenses = 'accounting.expenses';
  static const accountingPayables = 'accounting.payables';
  static const accountingReceivables = 'accounting.receivables';
  static const accountingLedger = 'accounting.ledger';
  static const hrRoster = 'hr.roster';
  static const hrAttendance = 'hr.attendance';
  static const hrLeave = 'hr.leave';
  static const hrTips = 'hr.tips';
  static const hrPayroll = 'hr.payroll';
  static const displaysControl = 'displays.control';
  static const reportsView = 'reports.view';
  static const adminUsers = 'admin.users';
  static const adminSettings = 'admin.settings';
  static const adminThemes = 'admin.themes';
  // Phase 9 (multi-outlet)
  static const outletsManage = 'outlets.manage';
  static const menuCentral = 'menu.central';
  static const hoView = 'ho.view';
  static const supplyIndent = 'supply.indent';
  static const supplyDispatch = 'supply.dispatch';
  static const supplyProduction = 'supply.production';
  static const franchiseManage = 'franchise.manage';
  // Phase 10 (online channels)
  static const onlineOrders = 'online.orders';
  static const onlineManage = 'online.manage';
  static const onlineSettlements = 'online.settlements';

  // Phase 11 (SaaS, monitoring, AI)
  static const subscriptionView = 'subscription.view';
  static const supportManage = 'support.manage';
  static const aiUse = 'ai.use';
}
