import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';

type Tx = Prisma.TransactionClient;

const OUTLET_SELECT = { id: true, name: true, code: true, timezone: true } as const;

/** Reads the supply posting needs (an indent with its lines and both outlets). Always inside the caller's transaction. */
@Injectable()
export class SupplyPostingRepository {
  findIndent(tx: Tx, id: string) {
    return tx.indent.findFirst({
      where: { id },
      include: { lines: true, fromOutlet: { select: OUTLET_SELECT }, toOutlet: { select: OUTLET_SELECT } },
    });
  }
}
