import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsOptional, IsString, Matches, MaxLength } from 'class-validator';

export class RequestLeaveDto {
  @IsString() typeKey!: string;
  @IsString() @Matches(/^\d{4}-\d{2}-\d{2}$/) fromDate!: string;
  @IsString() @Matches(/^\d{4}-\d{2}-\d{2}$/) toDate!: string;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() halfDay?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(200) reason?: string;
}
