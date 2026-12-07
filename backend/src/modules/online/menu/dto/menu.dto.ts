import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsBoolean, IsOptional, IsString, Matches, ValidateNested } from 'class-validator';

export class ChannelMenuChangeDto {
  @ApiProperty()
  @IsString()
  productId: string;

  @ApiPropertyOptional({ nullable: true, description: 'Omit or null for the product itself; required for products with variants' })
  @IsOptional()
  @IsString()
  variantId?: string | null;

  @ApiPropertyOptional({ nullable: true, example: '420.00', description: 'Channel price override; null clears it' })
  @IsOptional()
  @Transform(({ value }) => (typeof value === 'number' ? String(value) : value))
  @Matches(/^\d{1,10}(\.\d{1,2})?$/, { message: 'price must be a non-negative amount with at most 2 decimals' })
  price?: string | null;

  @ApiPropertyOptional()
  @IsOptional()
  @IsBoolean()
  listed?: boolean;
}

export class PutChannelMenuDto {
  @ApiProperty({ type: [ChannelMenuChangeDto] })
  @IsArray()
  @ArrayMaxSize(500)
  @ValidateNested({ each: true })
  @Type(() => ChannelMenuChangeDto)
  changes: ChannelMenuChangeDto[];
}

export class PublishMenuDto {
  @ApiPropertyOptional({ description: 'Publish anyway, skipping the items that have problems' })
  @IsOptional()
  @IsBoolean()
  force?: boolean;
}
