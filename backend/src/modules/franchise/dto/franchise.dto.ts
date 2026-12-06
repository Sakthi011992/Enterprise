import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsIn, IsOptional, IsString, IsUUID, Matches, MaxLength } from 'class-validator';

const MONTH_RE = /^\d{4}-(0[1-9]|1[0-2])$/;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const AMOUNT_RE = /^\d{1,12}(\.\d{1,2})?$/;
/** JSON numbers are accepted too: they are turned into strings before validation. */
const Amount = () => Transform(({ value }) => (typeof value === 'number' ? String(value) : value));

export class StatementTargetDto {
  @ApiProperty({ description: 'The franchise outlet' }) @IsUUID() outletId!: string;
  @ApiProperty({ example: '2026-11' }) @Matches(MONTH_RE, { message: 'month must be YYYY-MM' }) month!: string;
}

export class ListStatementsQuery {
  @ApiPropertyOptional() @IsOptional() @IsUUID() outletId?: string;
  @ApiPropertyOptional({ enum: ['DRAFT', 'ISSUED', 'PAID', 'VOID'] }) @IsOptional() @IsIn(['DRAFT', 'ISSUED', 'PAID', 'VOID']) status?: 'DRAFT' | 'ISSUED' | 'PAID' | 'VOID';
}

export class VoidStatementDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(200) reason?: string;
}

export class CreateReceiptDto {
  @ApiProperty() @IsUUID() outletId!: string;
  @ApiPropertyOptional({ description: 'Pay a statement' }) @IsOptional() @IsUUID() statementId?: string;
  @ApiPropertyOptional({ description: 'Pay a supply invoice (the indent id)' }) @IsOptional() @IsUUID() indentId?: string;
  @ApiProperty({ example: '2026-12-02' }) @Matches(DATE_RE) date!: string;
  @ApiProperty({ example: '117056.00' }) @Amount() @Matches(AMOUNT_RE, { message: 'amount must have at most 2 decimals' }) amount!: string;
  @ApiProperty({ enum: ['BANK', 'CASH', 'UPI'] }) @IsIn(['BANK', 'CASH', 'UPI']) method!: 'BANK' | 'CASH' | 'UPI';
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) reference?: string;
}

export class ListReceiptsQuery {
  @ApiPropertyOptional() @IsOptional() @IsUUID() outletId?: string;
  @ApiPropertyOptional() @IsOptional() @IsUUID() statementId?: string;
}

export class AccountQuery {
  @ApiPropertyOptional({ description: 'The franchise outlet; a franchise session always gets its own' }) @IsOptional() @IsUUID() outletId?: string;
}
