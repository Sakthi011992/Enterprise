import { BadRequestException, Injectable } from '@nestjs/common';
import { LoginMethod } from '@prisma/client';
import { LoginMethodRepository } from './login-method.repository';

/** Effective state of a method that has no config row. STATIC (password) is on by default, GOOGLE is opt-in. */
const DEFAULT_ENABLED: Record<LoginMethod, boolean> = {
  [LoginMethod.STATIC]: true,
  [LoginMethod.GOOGLE]: false,
};

@Injectable()
export class LoginMethodService {
  constructor(private repo: LoginMethodRepository) {}

  async getEnabled(): Promise<LoginMethod[]> {
    const configs = await this.getAll();
    return configs.filter((c) => c.enabled).map((c) => c.method);
  }

  /** Stored rows, plus a default row for any method that was never configured. */
  async getAll() {
    const rows = await this.repo.findAll();
    const missing = (Object.keys(DEFAULT_ENABLED) as LoginMethod[])
      .filter((method) => !rows.some((r) => r.method === method))
      .map((method) => ({ method, enabled: DEFAULT_ENABLED[method] }));
    return [...rows, ...missing];
  }

  async setEnabled(method: LoginMethod, enabled: boolean) {
    if (!enabled) {
      const enabledMethods = await this.getEnabled();
      if (enabledMethods.length <= 1 && enabledMethods.includes(method)) {
        throw new BadRequestException('Cannot disable the last login method');
      }
    }
    return this.repo.upsert(method, enabled);
  }

  async assertEnabled(method: LoginMethod) {
    const config = await this.repo.findOne(method);
    if (!(config ? config.enabled : DEFAULT_ENABLED[method])) {
      throw new BadRequestException(`Login method ${method} is not enabled`);
    }
  }
}
