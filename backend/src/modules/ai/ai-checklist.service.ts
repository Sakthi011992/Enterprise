import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { AiRepository } from './ai.repository';

export interface ChecklistStep {
  key: 'menu' | 'taxes' | 'staff' | 'floor_plan' | 'printers' | 'payment_methods' | 'branding';
  label: string;
  done: boolean;
}

/** The 7-step setup checklist, computed from data (nothing is stored). */
@Injectable()
export class AiChecklistService {
  constructor(private repo: AiRepository) {}

  async get(auth: AuthUser): Promise<{ steps: ChecklistStep[]; done: number; total: number }> {
    const c = await this.repo.checklistCounts(auth.outletId);
    const steps: ChecklistStep[] = [
      { key: 'menu', label: 'Add your menu', done: c.products > 0 },
      { key: 'taxes', label: 'Set up taxes', done: c.taxClasses > 0 },
      { key: 'staff', label: 'Invite your staff', done: c.users > 1 },
      { key: 'floor_plan', label: 'Draw the floor plan', done: c.tables > 0 },
      { key: 'printers', label: 'Connect printers', done: c.printers > 0 },
      { key: 'payment_methods', label: 'Turn on payment methods', done: c.paymentMethods > 0 },
      { key: 'branding', label: 'Add your logo and theme', done: c.logos > 0 },
    ];
    return { steps, done: steps.filter((s) => s.done).length, total: steps.length };
  }
}
