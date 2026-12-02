import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { ArrayMinSize, ArrayUnique, IsArray, IsIn, IsNotEmpty, IsOptional, IsString, IsUUID, Matches, MaxLength } from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

export class BankImportQueryDto {
  @ApiPropertyOptional({ example: 'BANK', description: 'systemKey of the bank account the statement belongs to' })
  @IsOptional()
  @IsString()
  @MaxLength(40)
  accountKey?: string;
}

export class BankLinesQueryDto {
  @ApiPropertyOptional({ enum: ['UNMATCHED', 'MATCHED', 'IGNORED'] })
  @IsOptional()
  @IsIn(['UNMATCHED', 'MATCHED', 'IGNORED'])
  status?: 'UNMATCHED' | 'MATCHED' | 'IGNORED';

  @ApiPropertyOptional({ example: '2026-11-01' })
  @IsOptional()
  @Matches(DATE_RE, { message: 'from must be YYYY-MM-DD' })
  from?: string;

  @ApiPropertyOptional({ example: '2026-11-30' })
  @IsOptional()
  @Matches(DATE_RE, { message: 'to must be YYYY-MM-DD' })
  to?: string;
}

export class MatchBankLineDto {
  @ApiProperty({ type: [String], description: 'Ledger journal line ids: bank-account lines, or clearing-account lines for a card/UPI settlement' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayUnique()
  @IsUUID('all', { each: true })
  journalLineIds: string[];
}

export class CreateExpenseFromLineDto {
  @ApiProperty({ example: 'utilities', description: 'Key of an expense category in the accounting config' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(60)
  category: string;

  @ApiProperty({ example: 'Electricity board' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(120)
  paidTo: string;

  @ApiPropertyOptional({ example: '2026-11-18', description: 'Booking date when the statement date falls on a locked day; default the statement date' })
  @IsOptional()
  @Matches(DATE_RE, { message: 'date must be YYYY-MM-DD' })
  date?: string;
}
