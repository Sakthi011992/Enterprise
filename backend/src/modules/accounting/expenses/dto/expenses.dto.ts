import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsIn, IsNumber, IsOptional, IsString, Matches, MaxLength, Min, MinLength } from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
export const EXPENSE_PAID_FROM = ['CASH_DRAWER', 'PETTY_CASH', 'BANK'] as const;
export type ExpensePaidFrom = (typeof EXPENSE_PAID_FROM)[number];

export class ExpenseQueryDto {
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE, { message: 'from must be a date as YYYY-MM-DD' }) from?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE, { message: 'to must be a date as YYYY-MM-DD' }) to?: string;
  @ApiPropertyOptional({ description: 'Category key' }) @IsOptional() @IsString() @MaxLength(40) category?: string;
  @ApiPropertyOptional({ description: 'Default: the caller\'s outlet' }) @IsOptional() @IsString() @MaxLength(64) outletId?: string;
}

export class CreateExpenseDto {
  @ApiPropertyOptional({ description: 'YYYY-MM-DD; default today (business date)' })
  @IsOptional()
  @Matches(DATE_RE, { message: 'date must be a date as YYYY-MM-DD' })
  date?: string;

  @ApiProperty({ description: 'Category key from the accounting config' })
  @IsString()
  @MinLength(1)
  @MaxLength(40)
  category!: string;

  @ApiProperty({ example: 'Ice supplier' }) @IsString() @MinLength(1) @MaxLength(120) paidTo!: string;

  @ApiProperty({ description: 'Total including GST', example: 1800 })
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.01)
  amount!: number;

  @ApiPropertyOptional({ description: 'GST included in the amount (input credit)' })
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  gstAmount?: number;

  @ApiProperty({ enum: EXPENSE_PAID_FROM })
  @IsIn(EXPENSE_PAID_FROM as unknown as string[])
  paidFrom!: ExpensePaidFrom;

  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(80) reference?: string;

  @ApiPropertyOptional({ description: 'URL returned by POST /accounting/expenses/receipt' })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  receiptUrl?: string;

  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(500) notes?: string;
}

export class UpdateExpenseDto {
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE, { message: 'date must be a date as YYYY-MM-DD' }) date?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MinLength(1) @MaxLength(40) category?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MinLength(1) @MaxLength(120) paidTo?: string;
  @ApiPropertyOptional() @IsOptional() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) amount?: number;
  @ApiPropertyOptional() @IsOptional() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) gstAmount?: number;
  @ApiPropertyOptional({ enum: EXPENSE_PAID_FROM }) @IsOptional() @IsIn(EXPENSE_PAID_FROM as unknown as string[]) paidFrom?: ExpensePaidFrom;
  @ApiPropertyOptional({ description: 'Empty string clears it' }) @IsOptional() @IsString() @MaxLength(80) reference?: string;
  @ApiPropertyOptional({ description: 'Empty string removes the receipt' }) @IsOptional() @IsString() @MaxLength(500) receiptUrl?: string;
  @ApiPropertyOptional({ description: 'Empty string clears it' }) @IsOptional() @IsString() @MaxLength(500) notes?: string;
}
