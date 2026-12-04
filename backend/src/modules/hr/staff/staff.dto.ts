import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsDateString, IsInt, IsNumber, IsOptional, IsString, Matches, Max, MaxLength, Min, MinLength } from 'class-validator';

const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;

export class CreateStaffDto {
  @IsString() userId!: string;
  @IsString() @MinLength(1) @MaxLength(32) roleKey!: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(60) designation?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsString() defaultStationId?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) @Max(100_000) hourlyCost?: number | null;
  @ApiPropertyOptional() @IsOptional() @IsInt() @Min(1) @Max(168) maxWeeklyHours?: number;
  @ApiPropertyOptional() @IsOptional() @IsDateString() joinedOn?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() whatsappConsent?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() active?: boolean;
}

export class UpdateStaffDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MinLength(1) @MaxLength(32) roleKey?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(60) designation?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsString() defaultStationId?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) @Max(100_000) hourlyCost?: number | null;
  @ApiPropertyOptional() @IsOptional() @IsInt() @Min(1) @Max(168) maxWeeklyHours?: number;
  @ApiPropertyOptional() @IsOptional() @IsDateString() joinedOn?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() whatsappConsent?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() active?: boolean;
}

export class CreateStationDto {
  @IsString() @MinLength(1) @MaxLength(40) name!: string;
}

export class UpdateStationDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MinLength(1) @MaxLength(40) name?: string;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() active?: boolean;
}

export class CreateTemplateDto {
  @IsString() @MinLength(1) @MaxLength(40) name!: string;
  @IsString() @Matches(HHMM) startTime!: string;
  @IsString() @Matches(HHMM) endTime!: string;
  @ApiPropertyOptional() @IsOptional() @IsInt() @Min(0) @Max(480) breakMinutes?: number;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(20) color?: string | null;
}

export class UpdateTemplateDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MinLength(1) @MaxLength(40) name?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(HHMM) startTime?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(HHMM) endTime?: string;
  @ApiPropertyOptional() @IsOptional() @IsInt() @Min(0) @Max(480) breakMinutes?: number;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(20) color?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() active?: boolean;
}
