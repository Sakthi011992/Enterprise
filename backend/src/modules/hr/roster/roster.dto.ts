import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsInt, IsOptional, IsString, Matches, Max, MaxLength, Min } from 'class-validator';

const DATE = /^\d{4}-\d{2}-\d{2}$/;
const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;

export class RosterQueryDto {
  @ApiPropertyOptional({ description: 'Any date in the week, YYYY-MM-DD (default: this week)' }) @IsOptional() @IsString() weekStart?: string;
}

export class CreateShiftDto {
  @IsString() staffId!: string;
  @IsString() @Matches(DATE) date!: string;
  @ApiPropertyOptional() @IsOptional() @IsString() templateId?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(HHMM) startTime?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(HHMM) endTime?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() stationId?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsInt() @Min(0) @Max(480) breakMinutes?: number;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(140) note?: string | null;
  @ApiPropertyOptional({ description: 'Override OVER_WEEKLY_HOURS (audited)' }) @IsOptional() @IsBoolean() force?: boolean;
}

export class UpdateShiftDto {
  @ApiPropertyOptional() @IsOptional() @IsString() staffId?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(DATE) date?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() templateId?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(HHMM) startTime?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(HHMM) endTime?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() stationId?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsInt() @Min(0) @Max(480) breakMinutes?: number;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(140) note?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() force?: boolean;
}

export class CopyWeekDto {
  @IsString() @Matches(DATE) fromWeekStart!: string;
  @IsString() @Matches(DATE) toWeekStart!: string;
}

export class PublishDto {
  @IsString() @Matches(DATE) weekStart!: string;
}

export class CoverQueryDto {
  @IsString() shiftId!: string;
}
