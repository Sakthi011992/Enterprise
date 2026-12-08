import { Injectable } from '@nestjs/common';
import { PlatformRole } from '@prisma/client';
import { PrismaService } from '../../../prisma/prisma.service';

/** Data access for platform staff accounts and their trusted browsers. */
@Injectable()
export class PlatformAuthRepository {
  constructor(private prisma: PrismaService) {}

  findUserByEmail(email: string) {
    return this.prisma.platformUser.findUnique({ where: { email: email.trim().toLowerCase() } });
  }

  findUserById(id: string) {
    return this.prisma.platformUser.findUnique({ where: { id } });
  }

  listUsers() {
    return this.prisma.platformUser.findMany({ orderBy: { createdAt: 'asc' } });
  }

  createUser(data: { email: string; name: string; passwordHash: string; role: PlatformRole }) {
    return this.prisma.platformUser.create({ data: { ...data, email: data.email.trim().toLowerCase() } });
  }

  updateUser(id: string, data: { totpSecretEnc?: string | null; totpEnabled?: boolean; lastLoginAt?: Date; isActive?: boolean }) {
    return this.prisma.platformUser.update({ where: { id }, data });
  }

  createTrusted(data: { platformUserId: string; tokenHash: string; expiresAt: Date; userAgent?: string | null; ip?: string | null }) {
    return this.prisma.platformTrustedDevice.create({ data });
  }

  /** The trusted browser for this token hash and user, not yet expired at `now`. */
  findTrusted(platformUserId: string, tokenHash: string, now: Date) {
    return this.prisma.platformTrustedDevice.findFirst({ where: { platformUserId, tokenHash, expiresAt: { gt: now } } });
  }

  deleteTrustedByHash(tokenHash: string) {
    return this.prisma.platformTrustedDevice.deleteMany({ where: { tokenHash } });
  }

  deleteTrustedForUser(platformUserId: string) {
    return this.prisma.platformTrustedDevice.deleteMany({ where: { platformUserId } });
  }

  purgeExpiredTrusted(now: Date) {
    return this.prisma.platformTrustedDevice.deleteMany({ where: { expiresAt: { lte: now } } });
  }
}
