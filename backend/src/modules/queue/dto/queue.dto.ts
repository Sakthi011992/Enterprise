import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsIn, IsInt, IsNotEmpty, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';

// Text fields are loosely typed on purpose: QueueService validates them and answers with the stable error
// codes of PLAN 2.4 (GUEST_NAME_REQUIRED, PHONE_INVALID, CONSENT_REQUIRED, ...).

export class CreateQueueEntryDto {
  @ApiPropertyOptional() @IsOptional() @IsString() guestName?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() phone?: string | null;
  @IsInt() @Min(1) @Max(30) partySize: number;
  @ApiPropertyOptional() @IsOptional() @IsString() areaId?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) notes?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() whatsappConsent?: boolean;
}

export class UpdateQueueEntryDto {
  @ApiPropertyOptional() @IsOptional() @IsString() guestName?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() phone?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsInt() @Min(1) @Max(30) partySize?: number;
  @ApiPropertyOptional() @IsOptional() @IsString() areaId?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) notes?: string | null;
}

export class QueueListQueryDto {
  @ApiPropertyOptional({ enum: ['active', 'called', 'on_hold', 'seated', 'closed'] })
  @IsOptional()
  @IsIn(['active', 'called', 'on_hold', 'seated', 'closed'])
  status?: 'active' | 'called' | 'on_hold' | 'seated' | 'closed';

  @ApiPropertyOptional({ enum: ['A', 'B', 'C'] })
  @IsOptional()
  @IsIn(['A', 'B', 'C'])
  group?: 'A' | 'B' | 'C';
}

export class SeatQueueEntryDto {
  @IsString() @IsNotEmpty() tableId: string;
}

export class CancelQueueEntryDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) reason?: string;
}

export class LinkTabDto {
  @IsString() @IsNotEmpty() tabId: string;
}

export class DevInboundDto {
  @IsString() @IsNotEmpty() phone: string;
  @IsString() text: string;
}

export class PublicJoinDto {
  @ApiPropertyOptional() @IsOptional() @IsString() guestName?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() phone?: string;
  @IsInt() @Min(1) @Max(30) partySize: number;
  @ApiPropertyOptional() @IsOptional() @IsString() areaId?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() whatsappConsent?: boolean;
}
