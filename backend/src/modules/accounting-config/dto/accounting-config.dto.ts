import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  Equals,
  IsArray,
  IsBoolean,
  IsInt,
  IsNumber,
  IsObject,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';

export class ExpenseCategoryDto {
  @IsString() @Matches(/^[a-z][a-z0-9_]{0,31}$/) key!: string;
  @IsString() @MinLength(1) @MaxLength(40) name!: string;
  @IsString() @MinLength(1) @MaxLength(64) accountId!: string;
}

export class TallyConfigDto {
  @IsString() @MaxLength(120) companyName!: string;
  @IsString() @MinLength(1) @MaxLength(60) salesVoucherType!: string;
  @IsString() @MinLength(1) @MaxLength(60) purchaseVoucherType!: string;
}

/** PUT /accounting/config. The full object is required (every field of AccountingConfigValue). */
export class UpdateAccountingConfigDto {
  @IsInt() @Min(1) @Max(12) financialYearStartMonth!: number;

  /** taxClassId to ledger account id; both sides are checked by the service. */
  @IsObject() revenueAccountByTaxClass!: Record<string, string>;

  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(40)
  @ValidateNested({ each: true })
  @Type(() => ExpenseCategoryDto)
  expenseCategories!: ExpenseCategoryDto[];

  @Equals('BANK_CHARGES') cardFeeAccountKey!: 'BANK_CHARGES';
  @IsInt() @Min(0) @Max(365) defaultPaymentTermsDays!: number;
  @IsBoolean() lockRequiresPin!: boolean;
  @IsNumber() @Min(0) @Max(100000) cashDifferenceTolerance!: number;

  @ValidateNested()
  @Type(() => TallyConfigDto)
  tally!: TallyConfigDto;
}
