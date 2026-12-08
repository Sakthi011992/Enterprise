import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsISO8601, IsNotEmpty, IsOptional, IsString, MaxLength } from 'class-validator';

export class InvoiceQueryDto {
  @ApiPropertyOptional({ enum: ['DRAFT', 'ISSUED', 'PAID', 'OVERDUE', 'VOID'] })
  @IsOptional()
  @IsIn(['DRAFT', 'ISSUED', 'PAID', 'OVERDUE', 'VOID'])
  status?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  tenantId?: string;
}

export class RecordPaymentDto {
  @ApiProperty({ example: '2026-12-10' })
  @IsISO8601()
  paidAt!: string;

  @ApiProperty({ enum: ['BANK', 'UPI', 'CHEQUE', 'OTHER'] })
  @IsIn(['BANK', 'UPI', 'CHEQUE', 'OTHER'])
  method!: 'BANK' | 'UPI' | 'CHEQUE' | 'OTHER';

  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(120)
  reference!: string;
}

export class VoidInvoiceDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(500)
  reason!: string;
}
