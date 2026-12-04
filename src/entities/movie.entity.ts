import { BaseTimeStampEntity } from 'src/utils/config/database/base-entity';
import { Column, Entity, ManyToMany } from 'typeorm';
import { FormatEntity } from './format.entity';

export enum EMovieStatus {
  COMING_SOON = 'coming_soon',
  NOW_SHOWING = 'now_showing',
  ENDED = 'ended',
  INACTIVE = 'inactive',
}

@Entity('movie')
export class MovieEntity extends BaseTimeStampEntity {
  @Column({ type: 'varchar', length: 255 })
  title: string;

  @Column({ type: 'text' })
  description: string;

  @Column({ type: 'int' })
  duration_minutes: number;

  @Column({ type: 'varchar', length: 10 })
  age_rating: string;

  @Column({ type: 'varchar', length: 50, default: 'vi' })
  original_language: string;

  @Column({ type: 'varchar', length: 200, nullable: true })
  director?: string;

  @Column({ type: 'varchar', length: 500, nullable: true })
  poster_url?: string;

  @Column({ type: 'varchar', length: 500, nullable: true })
  trailer_url?: string;

  @Column({
    type: 'enum',
    enum: EMovieStatus,
    default: EMovieStatus.COMING_SOON,
  })
  status: EMovieStatus;

  @Column({ type: 'date' })
  release_date: Date;

  @Column({ type: 'date', nullable: true })
  end_date?: Date;

  @Column({ type: 'boolean', default: false })
  is_now_showing: boolean;

  @Column({ type: 'int', default: 0 })
  total_formats: number;

  @Column({ type: 'decimal', precision: 12, scale: 2, default: 0 })
  max_format_surcharge: number;

  @Column({ type: 'varchar', length: 20, default: 'standard' })
  movie_tier: string;

  @ManyToMany(() => FormatEntity, (format) => format.movies)
  formats: FormatEntity[];
}
