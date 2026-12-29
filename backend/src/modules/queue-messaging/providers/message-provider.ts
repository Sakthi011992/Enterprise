import { QueueMessageKind } from '@prisma/client';

export const QUEUE_WHATSAPP_PROVIDER = 'QUEUE_WHATSAPP_PROVIDER';
export const QUEUE_SMS_PROVIDER = 'QUEUE_SMS_PROVIDER';

/** The provider refused the message for a reason a retry cannot fix (bad number, template not approved, bad token). */
export class PermanentSendError extends Error {}

export interface MessageProvider {
  readonly channel: 'WHATSAPP' | 'SMS';
  send(
    to: string,
    body: string,
    opts: { kind: QueueMessageKind; locale: string; vars: Record<string, string> },
  ): Promise<{ providerId: string }>;
}

/** True when messages really go out through Meta; false for the default log driver (nothing leaves the server). */
export function whatsappIsLive(): boolean {
  return process.env.WHATSAPP_DRIVER === 'meta';
}
