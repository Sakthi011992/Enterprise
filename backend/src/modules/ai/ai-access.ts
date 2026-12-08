import { AuthUser } from '../../common/decorators/current-user.decorator';
import { PermissionsService } from '../personas/permissions.service';
import { PermissionRequirement, requireAnyPermission } from '../inventory/access';

/**
 * What the user needs to apply (or undo) a change set: the same permission the matching manual screen asks for
 * (products/categories: menu.central, users: admin.users, stock items: menu.edit or stock.purchaseOrders, vendors:
 * stock.purchaseOrders, happy hours: menu.edit). `ai.use` EDIT is checked on the route by @Can.
 */
export const KIND_PERMISSIONS: Record<string, PermissionRequirement[]> = {
  MENU: [['menu.central', 'EDIT']],
  STAFF: [['admin.users', 'EDIT']],
  INVENTORY_ITEMS: [
    ['menu.edit', 'EDIT'],
    ['stock.purchaseOrders', 'EDIT'],
  ],
  VENDORS: [['stock.purchaseOrders', 'EDIT']],
  PRICE_RULE: [['menu.edit', 'EDIT']],
};

/** Throws 403 PERMISSION_DENIED naming the missing permission. */
export function assertCanChange(permissions: PermissionsService, auth: AuthUser, kind: string): void {
  const needs = KIND_PERMISSIONS[kind];
  if (!needs) return;
  requireAnyPermission(permissions, auth, needs);
}
