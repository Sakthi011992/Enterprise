import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsIn, IsOptional, IsString, IsUUID, Matches, MaxLength } from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const AMOUNT_RE = /^\d{1,12}(\.\d{1,2})?$/;
const SIGNED_RE = /^-?\d{1,12}(\.\d{1,2})?$/;
/** JSON numbers are accepted too: they are turned into strings before validation. */
const Amount = () => Transform(({ value }) => (typeof value === 'number' ? String(value) : value));

export class SettlementPeriodDto {
  @ApiProperty() @IsUUID() channelId!: string;
  @ApiProperty({ example: '2026-12-01' }) @Matches(DATE_RE, { message: 'periodFrom must be YYYY-MM-DD' }) periodFrom!: string;
  @ApiProperty({ example: '2026-12-07' }) @Matches(DATE_RE, { message: 'periodTo must be YYYY-MM-DD' }) periodTo!: string;
}

export class CreateSettlementDto extends SettlementPeriodDto {
  @ApiProperty({ example: '2026-12-09' }) @Matches(DATE_RE, { message: 'payoutDate must be YYYY-MM-DD' }) payoutDate!: string;
  @ApiPropertyOptional({ description: 'UTR or statement id' }) @IsOptional() @IsString() @MaxLength(120) reference?: string;
  @ApiProperty({ example: '263.00' }) @Amount() @Matches(AMOUNT_RE, { message: 'commission must have at most 2 decimals' }) commission!: string;
  @ApiPropertyOptional({ example: '47.34' }) @IsOptional() @Amount() @Matches(AMOUNT_RE) commissionGst?: string;
  @ApiPropertyOptional({ example: '12.00' }) @IsOptional() @Amount() @Matches(AMOUNT_RE) tds?: string;
  @ApiPropertyOptional() @IsOptional() @Amount() @Matches(AMOUNT_RE) otherDeductions?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(200) otherNote?: string;
  @ApiPropertyOptional({ description: 'Extra paid by the platform (negative = an extra deduction)' }) @IsOptional() @Amount() @Matches(SIGNED_RE) adjustments?: string;
  @ApiProperty({ example: '872.66' }) @Amount() @Matches(AMOUNT_RE, { message: 'payout must have at most 2 decimals' }) payout!: string;
}

export class UpdateSettlementDto {
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE) periodFrom?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE) periodTo?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE) payoutDate?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) reference?: string;
  @ApiPropertyOptional() @IsOptional() @Amount() @Matches(AMOUNT_RE) commission?: string;
  @ApiPropertyOptional() @IsOptional() @Amount() @Matches(AMOUNT_RE) commissionGst?: string;
  @ApiPropertyOptional() @IsOptional() @Amount() @Matches(AMOUNT_RE) tds?: string;
  @ApiPropertyOptional() @IsOptional() @Amount() @Matches(AMOUNT_RE) otherDeductions?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(200) otherNote?: string;
  @ApiPropertyOptional() @IsOptional() @Amount() @Matches(SIGNED_RE) adjustments?: string;
  @ApiPropertyOptional() @IsOptional() @Amount() @Matches(AMOUNT_RE) payout?: string;
}

export class ListSettlementsQuery {
  @ApiPropertyOptional() @IsOptional() @IsUUID() channelId?: string;
  @ApiPropertyOptional({ enum: ['DRAFT', 'POSTED', 'VOID'] }) @IsOptional() @IsIn(['DRAFT', 'POSTED', 'VOID']) status?: 'DRAFT' | 'POSTED' | 'VOID';
}

export class VoidSettlementDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(200) reason?: string;
}
