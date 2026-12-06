import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { AccountingRepository } from './accounting.repository';
import { BookScope, effectiveBook, parseBook } from './book';

/**
 * Resolves the `book` query value of an accounting report or export for the caller (PLAN 2.6).
 * A franchise session is forced to `outlet:<its own outlet>`; others get the company book by default.
 */
@Injectable()
export class AccountingBookService {
  constructor(private repo: AccountingRepository) {}

  async resolve(auth: Pick<AuthUser, 'tenantId' | 'outletId'>, raw?: string | null): Promise<BookScope> {
    const request = parseBook(raw);
    const ownership = await this.repo.outletOwnership(auth.outletId);
    if (request.kind === 'outlet' && request.outletId !== auth.outletId && (await this.repo.outletOwnership(request.outletId)) === null) {
      throw apiError(404, 'OUTLET_NOT_FOUND', 'Outlet not found');
    }
    const franchiseOutletIds = request.kind === 'company' ? await this.repo.franchiseOutletIds(auth.tenantId) : [];
    return effectiveBook(request, { outletId: auth.outletId, ownership }, franchiseOutletIds);
  }
}
