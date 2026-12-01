import { Injectable } from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { levelAtLeast, PermissionKey } from '../../common/permissions/catalog';
import { AuthRepository } from '../auth/auth.repository';
import { PermissionsService } from '../personas/permissions.service';
import { DayCloseRepository } from './day-close.repository';

// Same lockout rule as the Phase 1 tablet PIN login and ApprovalsService.verifyPin. Keep in step with them.
const MAX_PIN_ATTEMPTS = 3;
const PIN_LOCK_MS = 5 * 60_000;

/**
 * Manager PIN check for the day lock. `ApprovalsService.verifyPin` is private and works for a known user, while the
 * Z lock only receives a PIN: it is matched against the staff of this outlet whose persona holds the permission.
 * Wrong PINs count against the signed-in user's own PIN record (3 wrong tries lock it for 5 minutes).
 */
@Injectable()
export class ManagerPinService {
  constructor(
    private repo: DayCloseRepository,
    private authRepo: AuthRepository,
    private permissions: PermissionsService,
  ) {}

  /** Returns the id of the user whose PIN matched; that user holds `key` at `min` or above at this outlet. */
  async verifyManager(auth: AuthUser, pin: string, key: PermissionKey, min: 'EDIT' | 'APPROVE' = 'EDIT'): Promise<string> {
    const staff = await this.repo.outletStaff(auth.outletId);
    const eligible: string[] = [];
    for (const s of staff) {
      const matrix = await this.permissions.forPersona(s.personaId);
      if (levelAtLeast(matrix[key]?.level ?? 'NONE', min)) eligible.push(s.userId);
    }
    // The signed-in user first: the common case is a manager locking their own day.
    eligible.sort((a, b) => (a === auth.userId ? -1 : b === auth.userId ? 1 : 0));
    return this.match(auth.userId, pin, eligible);
  }

  /** The signed-in user types their own PIN. Returns their id. */
  async verifySelf(auth: AuthUser, pin: string): Promise<string> {
    return this.match(auth.userId, pin, [auth.userId]);
  }

  private async match(actorId: string, pin: string, candidateIds: string[]): Promise<string> {
    const now = new Date();
    const own = await this.authRepo.findStaffPin(actorId);
    if (own?.lockedUntil && own.lockedUntil > now) throw this.lockedError(own.lockedUntil);

    for (const userId of candidateIds) {
      const row = userId === actorId ? own : await this.authRepo.findStaffPin(userId);
      if (!row) continue;
      if (row.lockedUntil && row.lockedUntil > now) continue;
      if (await bcrypt.compare(pin, row.pinHash)) {
        if (row.failedAttempts > 0 || row.lockedUntil) await this.authRepo.updateStaffPin(userId, { failedAttempts: 0, lockedUntil: null });
        return userId;
      }
    }

    if (!own) throw apiError(401, 'PIN_INVALID', 'Incorrect PIN');
    // An expired lock starts a fresh cycle of attempts.
    const failed = (own.lockedUntil ? 0 : own.failedAttempts) + 1;
    if (failed >= MAX_PIN_ATTEMPTS) {
      const lockedUntil = new Date(now.getTime() + PIN_LOCK_MS);
      await this.authRepo.updateStaffPin(actorId, { failedAttempts: failed, lockedUntil });
      throw this.lockedError(lockedUntil);
    }
    await this.authRepo.updateStaffPin(actorId, { failedAttempts: failed, lockedUntil: null });
    throw apiError(401, 'PIN_INVALID', 'Incorrect PIN', { attemptsLeft: MAX_PIN_ATTEMPTS - failed });
  }

  private lockedError(lockedUntil: Date) {
    return apiError(423, 'PIN_LOCKED', 'Too many wrong PINs. Try again later.', { lockedUntil: lockedUntil.toISOString() });
  }
}
