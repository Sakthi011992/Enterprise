import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
/** Phase 9: which book a report reads: `company` (default) or `outlet:<outlet id>`. A franchise session is forced to its own outlet's book. */
const BOOK_RE = /^(company|outlet:[0-9a-fA-F-]{36})$/;
const BOOK_DOC = { description: 'company (default) | outlet:<outlet id>', example: 'company' };
const ACCOUNT_TYPES = ['ASSET', 'LIABILITY', 'EQUITY', 'INCOME', 'EXPENSE'] as const;
const SOURCES = [
  'MANUAL',
  'DAY_CLOSE',
  'COGS',
  'WASTAGE',
  'BILL',
  'DEBIT_NOTE',
  'VENDOR_PAYMENT',
  'EXPENSE',
  'CASH_MOVEMENT',
  'HOUSE_SETTLEMENT',
  'BANK_MATCH',
  'OPENING',
  'TIP_PAYOUT',
  'INTER_OUTLET',
  'FRANCHISE_SUPPLY',
  'ROYALTY',
  'FRANCHISE_RECEIPT',
] as const;
/** A decimal amount with at most 2 places, as a string or number in the JSON body. */
const AMOUNT_RE = /^\d{1,12}(\.\d{1,2})?$/;
/** JSON numbers are accepted too: they are turned into strings before validation. */
const Amount = () => Transform(({ value }) => (typeof value === 'number' ? String(value) : value));

export class AccountsQueryDto {
  @ApiPropertyOptional({ example: '2026-11-30', description: 'Balances as of this date (default: all postings)' })
  @IsOptional()
  @Matches(DATE_RE)
  asOf?: string;

  @ApiPropertyOptional() @IsOptional() @IsUUID() outletId?: string;
  @ApiPropertyOptional(BOOK_DOC) @IsOptional() @Matches(BOOK_RE, { message: 'book must be company or outlet:<outlet id>' }) book?: string;
}

export class CreateAccountDto {
  @ApiProperty({ example: '6095' }) @IsString() @Matches(/^[0-9A-Za-z.\-]{1,12}$/) code!: string;
  @ApiProperty({ example: 'Pest control' }) @IsString() @MinLength(1) @MaxLength(80) name!: string;
  @ApiProperty({ enum: ACCOUNT_TYPES }) @IsIn(ACCOUNT_TYPES as unknown as string[]) type!: (typeof ACCOUNT_TYPES)[number];
  @ApiPropertyOptional({ description: 'Parent account of the same type' }) @IsOptional() @IsUUID() parentId?: string;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() isGroup?: boolean;
  @ApiPropertyOptional({ description: 'Ledger name in Tally (default: the account name)' }) @IsOptional() @IsString() @MaxLength(120) tallyName?: string;
}

export class UpdateAccountDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @Matches(/^[0-9A-Za-z.\-]{1,12}$/) code?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MinLength(1) @MaxLength(80) name?: string;
  @ApiPropertyOptional({ enum: ACCOUNT_TYPES }) @IsOptional() @IsIn(ACCOUNT_TYPES as unknown as string[]) type?: (typeof ACCOUNT_TYPES)[number];
  @ApiPropertyOptional({ description: 'null moves the account to the top level' }) @IsOptional() @IsUUID() parentId?: string | null;
  @ApiPropertyOptional({ description: 'null or empty clears it' }) @IsOptional() @IsString() @MaxLength(120) tallyName?: string | null;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() active?: boolean;
}

export class LedgerQueryDto {
  @ApiProperty() @IsUUID() accountId!: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE) from?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE) to?: string;
  @ApiPropertyOptional({ description: 'Vendor or customer id (sub-ledger)' }) @IsOptional() @IsString() @MaxLength(64) partyId?: string;
  @ApiPropertyOptional() @IsOptional() @IsUUID() outletId?: string;
  @ApiPropertyOptional(BOOK_DOC) @IsOptional() @Matches(BOOK_RE, { message: 'book must be company or outlet:<outlet id>' }) book?: string;

  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page = 1;
  @ApiPropertyOptional({ default: 100, maximum: 500 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(500) limit = 100;
}

export class JournalsQueryDto {
  @ApiPropertyOptional({ enum: SOURCES }) @IsOptional() @IsIn(SOURCES as unknown as string[]) source?: (typeof SOURCES)[number];
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE) from?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE) to?: string;
  @ApiPropertyOptional() @IsOptional() @IsUUID() outletId?: string;
  @ApiPropertyOptional(BOOK_DOC) @IsOptional() @Matches(BOOK_RE, { message: 'book must be company or outlet:<outlet id>' }) book?: string;

  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page = 1;
  @ApiPropertyOptional({ default: 20, maximum: 100 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) limit = 20;
}

export class JournalLineDto {
  @ApiProperty() @IsUUID() accountId!: string;
  @ApiPropertyOptional({ example: '1500.00' }) @IsOptional() @Amount() @Matches(AMOUNT_RE) debit?: string;
  @ApiPropertyOptional({ example: '1500.00' }) @IsOptional() @Amount() @Matches(AMOUNT_RE) credit?: string;
  @ApiPropertyOptional({ enum: ['VENDOR', 'CUSTOMER'] }) @IsOptional() @IsIn(['VENDOR', 'CUSTOMER']) partyType?: 'VENDOR' | 'CUSTOMER';
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(64) partyId?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(200) memo?: string;
}

/** POST /accounting/journals: a manual journal. Amounts are strings (or numbers) with up to 2 decimals. */
export class CreateJournalDto {
  @ApiProperty({ example: '2026-11-20' }) @Matches(DATE_RE) date!: string;
  @ApiProperty() @IsString() @MinLength(1) @MaxLength(240) narration!: string;
  @ApiPropertyOptional({ description: 'Outlet whose lock applies; without it any locked outlet blocks the date' }) @IsOptional() @IsUUID() outletId?: string;

  @ApiProperty({ type: [JournalLineDto] })
  @IsArray()
  @ArrayMinSize(2)
  @ArrayMaxSize(200)
  @ValidateNested({ each: true })
  @Type(() => JournalLineDto)
  lines!: JournalLineDto[];
}

export class ReverseJournalDto {
  @ApiProperty() @IsString() @MinLength(1) @MaxLength(200) reason!: string;
}

export class PlQueryDto {
  @ApiProperty({ example: '2026-11-01' }) @Matches(DATE_RE) from!: string;
  @ApiProperty({ example: '2026-11-30' }) @Matches(DATE_RE) to!: string;
  @ApiPropertyOptional() @IsOptional() @IsUUID() outletId?: string;
  @ApiPropertyOptional(BOOK_DOC) @IsOptional() @Matches(BOOK_RE, { message: 'book must be company or outlet:<outlet id>' }) book?: string;
}

export class TrialBalanceQueryDto {
  @ApiPropertyOptional({ example: '2026-11-30', description: 'Default: today' }) @IsOptional() @Matches(DATE_RE) asOf?: string;
  @ApiPropertyOptional() @IsOptional() @IsUUID() outletId?: string;
  @ApiPropertyOptional(BOOK_DOC) @IsOptional() @Matches(BOOK_RE, { message: 'book must be company or outlet:<outlet id>' }) book?: string;
}

export class OpeningLineDto {
  @ApiProperty() @IsUUID() accountId!: string;
  @ApiPropertyOptional({ example: '25000.00' }) @IsOptional() @Amount() @Matches(AMOUNT_RE) debit?: string;
  @ApiPropertyOptional({ example: '25000.00' }) @IsOptional() @Amount() @Matches(AMOUNT_RE) credit?: string;
  @ApiPropertyOptional({ description: 'Vendor or customer sub-ledger party' }) @IsOptional() @IsIn(['VENDOR', 'CUSTOMER']) partyType?: 'VENDOR' | 'CUSTOMER';
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(64) partyId?: string;
}

/** POST /accounting/opening-balances: the balances at the books' start date. A balancing line to "Opening balances" (3010) is added when the lines do not balance. */
export class OpeningBalancesDto {
  @ApiProperty({ example: '2026-04-01' }) @Matches(DATE_RE) date!: string;

  @ApiProperty({ type: [OpeningLineDto] })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(300)
  @ValidateNested({ each: true })
  @Type(() => OpeningLineDto)
  lines!: OpeningLineDto[];
}
