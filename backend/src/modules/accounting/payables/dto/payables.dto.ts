import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const DATE_MSG = 'must be a date as YYYY-MM-DD';

export const BILL_STATUS_FILTERS = ['OPEN', 'PARTLY_PAID', 'PAID', 'CANCELLED'] as const;
export const PAID_FROM_KEYS = ['BANK', 'CASH', 'PETTY_CASH'] as const;
export const PAYMENT_MODES = ['NEFT', 'UPI', 'CHEQUE', 'CASH'] as const;

export class BillQueryDto {
  @ApiPropertyOptional({ enum: BILL_STATUS_FILTERS })
  @IsOptional()
  @IsIn(BILL_STATUS_FILTERS as unknown as string[])
  status?: (typeof BILL_STATUS_FILTERS)[number];

  @ApiPropertyOptional() @IsOptional() @IsUUID() vendorId?: string;

  @ApiPropertyOptional({ description: 'Bills due on or before this date (YYYY-MM-DD)' })
  @IsOptional()
  @Matches(DATE_RE, { message: `dueBefore ${DATE_MSG}` })
  dueBefore?: string;
}

export class AgeingQueryDto {
  @ApiPropertyOptional({ description: 'YYYY-MM-DD; default today' })
  @IsOptional()
  @Matches(DATE_RE, { message: `asOf ${DATE_MSG}` })
  asOf?: string;
}

export class UpdateBillDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(60) vendorInvoiceNo?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE, { message: `billDate ${DATE_MSG}` }) billDate?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE, { message: `dueDate ${DATE_MSG}` }) dueDate?: string;

  @ApiPropertyOptional() @IsOptional() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) taxableValue?: number;
  @ApiPropertyOptional() @IsOptional() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) gstAmount?: number;

  @ApiPropertyOptional({ description: 'IGST instead of CGST + SGST. Default: what the bill had, else intra-state' })
  @IsOptional()
  @IsBoolean()
  interState?: boolean;

  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(500) notes?: string;
}

export class CreateBillDto {
  @ApiProperty() @IsUUID() vendorId!: string;
  @ApiProperty() @Matches(DATE_RE, { message: `billDate ${DATE_MSG}` }) billDate!: string;

  @ApiPropertyOptional({ description: 'Default: bill date + the vendor payment terms' })
  @IsOptional()
  @Matches(DATE_RE, { message: `dueDate ${DATE_MSG}` })
  dueDate?: string;

  @ApiProperty() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) taxableValue!: number;
  @ApiProperty() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) gstAmount!: number;

  @ApiProperty({ description: 'Ledger account debited (an expense account)' })
  @IsString()
  @MaxLength(64)
  accountId!: string;

  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(60) vendorInvoiceNo?: string;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() interState?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(500) notes?: string;
}

export class AllocationDto {
  @ApiProperty() @IsUUID() billId!: string;
  @ApiProperty() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) amount!: number;
}

export class CreateVendorPaymentDto {
  @ApiProperty() @IsUUID() vendorId!: string;
  @ApiProperty() @Matches(DATE_RE, { message: `date ${DATE_MSG}` }) date!: string;
  @ApiProperty() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) amount!: number;

  @ApiProperty({ enum: PAID_FROM_KEYS })
  @IsIn(PAID_FROM_KEYS as unknown as string[])
  paidFrom!: (typeof PAID_FROM_KEYS)[number];

  @ApiProperty({ enum: PAYMENT_MODES })
  @IsIn(PAYMENT_MODES as unknown as string[])
  mode!: (typeof PAYMENT_MODES)[number];

  @ApiPropertyOptional({ description: 'NEFT/UTR/cheque number' })
  @IsOptional()
  @IsString()
  @MaxLength(80)
  reference?: string;

  @ApiPropertyOptional({ type: [AllocationDto], description: 'Applied first; the rest goes to the oldest due bills' })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => AllocationDto)
  allocations?: AllocationDto[];
}

export class VendorPaymentQueryDto {
  @ApiPropertyOptional() @IsOptional() @IsUUID() vendorId?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE, { message: `from ${DATE_MSG}` }) from?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE, { message: `to ${DATE_MSG}` }) to?: string;
}
