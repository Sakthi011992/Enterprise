import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsOptional,
  IsString,
  Matches,
  ValidateNested,
} from 'class-validator';

export const PRICE_ROUNDINGS = ['NONE', 'NEAREST_1', 'NEAREST_5', 'NEAREST_10'] as const;

export class OutletPricesQueryDto {
  @ApiPropertyOptional({ description: 'Comma-separated outlet ids; default: every outlet the caller may see' })
  @IsOptional()
  @IsString()
  outletIds?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  categoryId?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  search?: string;
}

export class OutletPriceChangeDto {
  @ApiProperty()
  @IsString()
  outletId: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  productId?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  variantId?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  comboId?: string;

  @ApiPropertyOptional({ type: String, nullable: true, description: 'Decimal string; null clears the override' })
  @IsOptional()
  @IsString()
  @Matches(/^\d{1,10}(\.\d{1,2})?$/, { message: 'price must be a decimal with at most 2 places' })
  price?: string | null;

  @ApiPropertyOptional({ description: 'Products and combos only' })
  @IsOptional()
  @IsBoolean()
  listed?: boolean;
}

export class PutOutletPricesDto {
  @ApiProperty({ type: [OutletPriceChangeDto] })
  @IsArray()
  @ArrayMaxSize(5000)
  @ValidateNested({ each: true })
  @Type(() => OutletPriceChangeDto)
  changes: OutletPriceChangeDto[];
}

export class BulkOutletPricesDto {
  @ApiProperty()
  @IsString()
  outletId: string;

  @ApiPropertyOptional({ type: [String] })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  categoryIds?: string[];

  @ApiPropertyOptional({ type: [String] })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  productIds?: string[];

  @ApiProperty({ enum: ['PERCENT', 'CLEAR'] })
  @IsIn(['PERCENT', 'CLEAR'])
  mode: 'PERCENT' | 'CLEAR';

  @ApiPropertyOptional({ example: '10', description: 'PERCENT only; negative lowers prices' })
  @IsOptional()
  @IsString()
  @Matches(/^-?\d{1,4}(\.\d{1,2})?$/, { message: 'percent must be a decimal number' })
  percent?: string;

  @ApiPropertyOptional({ enum: PRICE_ROUNDINGS })
  @IsOptional()
  @IsIn(PRICE_ROUNDINGS)
  rounding?: 'NONE' | 'NEAREST_1' | 'NEAREST_5' | 'NEAREST_10';

  @ApiProperty()
  @IsBoolean()
  dryRun: boolean;
}
