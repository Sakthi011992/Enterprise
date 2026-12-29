import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsOptional, IsString, MaxLength } from 'class-validator';

/** Body of POST /orders/:id/whatsapp-bill (Dec 2026, WhatsApp bill sharing). */
export class SendBillDto {
  @ApiPropertyOptional({ description: 'Guest mobile. Left out: the number of the customer on the order.' })
  @IsOptional()
  @IsString()
  @MaxLength(20)
  phone?: string;

  @ApiProperty({ description: 'The guest asked for the bill on WhatsApp' })
  @IsBoolean()
  consent: boolean;
}
