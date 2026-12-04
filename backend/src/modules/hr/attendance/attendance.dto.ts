import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsDateString, IsIn, IsOptional, IsString, Matches, MaxLength, MinLength } from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const DATE_MSG = 'must be a date as YYYY-MM-DD';

export const CLOCK_ACTIONS = ['IN', 'OUT', 'BREAK_START', 'BREAK_END'] as const;
export const EVENT_TYPES = ['CLOCK_IN', 'BREAK_START', 'BREAK_END', 'CLOCK_OUT'] as const;

export class ClockDto {
  @ApiProperty({ enum: CLOCK_ACTIONS })
  @IsIn(CLOCK_ACTIONS as unknown as string[])
  action!: (typeof CLOCK_ACTIONS)[number];

  @ApiPropertyOptional({ example: '1357', description: 'A staff PIN: acts for the PIN owner (POS device). Omit to act for yourself.' })
  @IsOptional()
  @IsString()
  @Matches(/^\d{4}$/, { message: 'pin must be 4 digits' })
  pin?: string;

  @ApiPropertyOptional({ description: 'With a PIN: the StaffProfile id picked after PIN_AMBIGUOUS. Only that person is checked.' })
  @IsOptional()
  @IsString()
  staffId?: string;
}

export class AttendanceRangeDto {
  @ApiProperty({ example: '2026-11-01' })
  @Matches(DATE_RE, { message: `from ${DATE_MSG}` })
  from!: string;

  @ApiProperty({ example: '2026-11-30' })
  @Matches(DATE_RE, { message: `to ${DATE_MSG}` })
  to!: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  staffId?: string;
}

export class AddEventDto {
  @ApiProperty() @IsString() staffId!: string;

  @ApiProperty({ enum: EVENT_TYPES })
  @IsIn(EVENT_TYPES as unknown as string[])
  type!: (typeof EVENT_TYPES)[number];

  @ApiProperty({ example: '2026-11-14T02:05:00+05:30' })
  @IsDateString()
  at!: string;

  @ApiProperty({ description: 'Why the manager is adding the event (kept in the audit trail)' })
  @IsString()
  @MinLength(3)
  @MaxLength(200)
  reason!: string;
}

export class EditEventDto {
  @ApiProperty({ example: '2026-11-14T02:05:00+05:30' })
  @IsDateString()
  at!: string;

  @ApiProperty()
  @IsString()
  @MinLength(3)
  @MaxLength(200)
  reason!: string;
}

export class MarkLeaveDto {
  @ApiProperty() @IsString() staffId!: string;

  @ApiProperty({ example: '2026-11-21' })
  @Matches(DATE_RE, { message: `date ${DATE_MSG}` })
  date!: string;

  @ApiProperty({ example: 'sick' })
  @IsString()
  @MinLength(1)
  @MaxLength(32)
  typeKey!: string;
}
