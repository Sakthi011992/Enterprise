import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsOptional, Matches } from 'class-validator';

export class ExportRangeDto {
  @ApiProperty({ example: '2026-11-01' })
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'from must be YYYY-MM-DD' })
  from: string;

  @ApiProperty({ example: '2026-11-30' })
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'to must be YYYY-MM-DD' })
  to: string;

  @ApiPropertyOptional({ description: 'company (default) | outlet:<outlet id>; a franchise session is forced to its own outlet', example: 'company' })
  @IsOptional()
  @Matches(/^(company|outlet:[0-9a-fA-F-]{36})$/, { message: 'book must be company or outlet:<outlet id>' })
  book?: string;
}
