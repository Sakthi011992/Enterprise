import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsArray,
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';

// Text and size fields are loosely typed on purpose: ReservationsService validates them and answers with the
// stable error codes of PLAN 2.5 (PARTY_SIZE_INVALID, PHONE_INVALID, SLOT_CLOSED, ...).

export class DepositDto {
  @ApiProperty() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) @Max(10_000_000) amount: number;
  @ApiProperty({ enum: ['CASH', 'UPI', 'CARD'] }) @IsIn(['CASH', 'UPI', 'CARD']) method: 'CASH' | 'UPI' | 'CARD';
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(100) reference?: string;
}

export class CreateReservationDto {
  @ApiPropertyOptional() @IsOptional() @IsString() guestName?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() phone?: string | null;
  @IsInt() partySize: number;
  @ApiProperty() @IsDateString() startAt: string;
  @ApiPropertyOptional() @IsOptional() @IsString() areaId?: string | null;
  @ApiPropertyOptional({ type: [String] }) @IsOptional() @IsArray() @IsString({ each: true }) tableIds?: string[];
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(40) occasion?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(200) notes?: string | null;
  @IsBoolean() whatsappConsent: boolean;
  @ApiPropertyOptional({ type: DepositDto }) @IsOptional() @ValidateNested() @Type(() => DepositDto) deposit?: DepositDto;
  @ApiPropertyOptional({ enum: ['CONFIRMED', 'UNCONFIRMED'] }) @IsOptional() @IsIn(['CONFIRMED', 'UNCONFIRMED']) status?: 'CONFIRMED' | 'UNCONFIRMED';
}

export class UpdateReservationDto {
  @ApiPropertyOptional() @IsOptional() @IsString() guestName?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() phone?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsInt() partySize?: number;
  @ApiPropertyOptional() @IsOptional() @IsDateString() startAt?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() areaId?: string | null;
  @ApiPropertyOptional({ type: [String] }) @IsOptional() @IsArray() @IsString({ each: true }) tableIds?: string[];
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(40) occasion?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(200) notes?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() whatsappConsent?: boolean;
  @ApiPropertyOptional({ type: DepositDto }) @IsOptional() @ValidateNested() @Type(() => DepositDto) deposit?: DepositDto;
  @ApiPropertyOptional({ enum: ['CONFIRMED', 'UNCONFIRMED'] }) @IsOptional() @IsIn(['CONFIRMED', 'UNCONFIRMED']) status?: 'CONFIRMED' | 'UNCONFIRMED';
}

export class ListReservationsQueryDto {
  @ApiPropertyOptional({ description: 'Outlet business day, YYYY-MM-DD' }) @IsOptional() @IsString() date?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() from?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() to?: string;
  @ApiPropertyOptional({ description: 'Comma separated statuses' }) @IsOptional() @IsString() status?: string;
}

export class AvailabilityQueryDto {
  @ApiPropertyOptional() @IsOptional() @IsString() date?: string;
  @ApiPropertyOptional() @IsOptional() @Type(() => Number) @IsInt() partySize?: number;
  @ApiPropertyOptional() @IsOptional() @IsString() areaId?: string;
}

export class SeatReservationDto {
  @ApiPropertyOptional({ type: [String] }) @IsOptional() @IsArray() @IsString({ each: true }) tableIds?: string[];
}

export class CancelReservationDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) reason?: string;
  @ApiPropertyOptional({ enum: ['REFUNDED', 'FORFEITED'] }) @IsOptional() @IsIn(['REFUNDED', 'FORFEITED']) deposit?: 'REFUNDED' | 'FORFEITED';
}

export class NoShowReservationDto {
  @ApiPropertyOptional({ enum: ['FORFEITED', 'REFUNDED'] }) @IsOptional() @IsIn(['FORFEITED', 'REFUNDED']) deposit?: 'FORFEITED' | 'REFUNDED';
}

export class PublicAvailabilityQueryDto {
  @ApiPropertyOptional() @IsOptional() @IsString() date?: string;
  @ApiPropertyOptional() @IsOptional() @Type(() => Number) @IsInt() partySize?: number;
  @ApiPropertyOptional() @IsOptional() @IsString() areaId?: string;
}

export class PublicBookDto {
  @ApiPropertyOptional() @IsOptional() @IsString() guestName?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() phone?: string;
  @IsInt() partySize: number;
  @ApiProperty() @IsDateString() startAt: string;
  @ApiPropertyOptional() @IsOptional() @IsString() areaId?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(40) occasion?: string | null;
  @IsBoolean() whatsappConsent: boolean;
}
