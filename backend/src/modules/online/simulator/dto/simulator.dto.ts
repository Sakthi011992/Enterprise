import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsIn, IsInt, IsNumber, IsOptional, IsString, Max, MaxLength, Min, ValidateNested } from 'class-validator';

export const SIM_STATUSES = ['Dispatched', 'Completed', 'Cancelled', 'customer_cancelled'] as const;

export class SimulatedItemDto {
  @ApiProperty({ description: 'Item ref: our productId, or "<productId>:<variantId>". Unknown refs make an unmatched line.' })
  @IsString()
  @MaxLength(200)
  ref: string;

  @ApiProperty({ example: 2 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(99)
  qty: number;

  @ApiPropertyOptional({ description: 'Unit price; defaults to the channel price' })
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  price?: number;
}

export class SimulateOrderDto {
  @ApiProperty()
  @IsString()
  channelId: string;

  @ApiPropertyOptional({ type: [SimulatedItemDto], description: 'Default: 2 x Chicken Biryani + 1 x Paneer Butter Masala at channel prices' })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(50)
  @ValidateNested({ each: true })
  @Type(() => SimulatedItemDto)
  items?: SimulatedItemDto[];

  @ApiPropertyOptional({ example: 30, description: 'Default 30' })
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  packaging?: number;

  @ApiPropertyOptional({ example: 50, description: 'Merchant-funded discount. Default 50' })
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  merchantDiscount?: number;

  @ApiPropertyOptional({ example: 'less spicy' })
  @IsOptional()
  @IsString()
  @MaxLength(300)
  instructions?: string;

  @ApiPropertyOptional({ enum: ['PARTNER', 'SELF'], description: 'Default PARTNER' })
  @IsOptional()
  @IsIn(['PARTNER', 'SELF'])
  deliveredBy?: 'PARTNER' | 'SELF';
}

export class SimulateStatusDto {
  @ApiProperty()
  @IsString()
  onlineOrderId: string;

  @ApiPropertyOptional({ enum: [...SIM_STATUSES] })
  @IsOptional()
  @IsIn(SIM_STATUSES)
  status?: (typeof SIM_STATUSES)[number];

  @ApiPropertyOptional({ example: 'arrived_at_store', description: 'Rider status text; sends a rider webhook first' })
  @IsOptional()
  @IsString()
  @MaxLength(100)
  riderStatus?: string;

  @ApiPropertyOptional({ example: 'Ravi' })
  @IsOptional()
  @IsString()
  @MaxLength(100)
  riderName?: string;
}
