import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsOptional, IsString, MaxLength } from 'class-validator';

export class ListSwapsQueryDto {
  @ApiPropertyOptional({ description: 'Comma separated: OFFERED,ACCEPTED,APPROVED,DECLINED,CANCELLED (default OFFERED,ACCEPTED)' }) @IsOptional() @IsString() status?: string;
}

export class ApproveSwapDto {
  @ApiPropertyOptional({ description: 'Override OVER_WEEKLY_HOURS for the colleague (audited)' }) @IsOptional() @IsBoolean() force?: boolean;
}

export class OfferSwapDto {
  @IsString() shiftId!: string;
  @IsString() toStaffId!: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(140) note?: string;
}
